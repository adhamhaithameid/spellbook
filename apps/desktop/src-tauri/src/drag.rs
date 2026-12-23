//! Native macOS text drag and clipboard.
use std::{
    cell::{Cell, RefCell},
    time::Instant,
};

use objc2::{
    AnyThread, DefinedClass, MainThreadMarker, MainThreadOnly, define_class, msg_send,
    rc::Retained,
    runtime::{AnyObject, NSObject, NSObjectProtocol, ProtocolObject},
};
use objc2_app_kit::{
    NSApplication, NSDragOperation, NSDraggingContext, NSDraggingItem, NSDraggingSession,
    NSDraggingSource, NSEvent, NSEventModifierFlags, NSEventType, NSImage, NSPasteboard,
    NSPasteboardNameDrag, NSPasteboardTypeString, NSRunningApplication, NSView,
};
use objc2_core_graphics::{CGEvent, CGWindowListCopyWindowInfo, CGWindowListOption};
use objc2_foundation::{
    NSArray, NSData, NSDictionary, NSNumber, NSPoint, NSProcessInfo, NSRect, NSSize, NSString,
};

use crate::compose::{Options, Part, Target, compose};

/// The pointer in points, from the top left of the main display.
type Point = (f64, f64);

pub struct Events {
    pub moved: Box<dyn Fn(Point)>,
    /// Runs once: the target's bundle id, or `None` if nothing accepted the card.
    pub ended: Box<dyn Fn(Option<String>, Point)>,
}

struct Ivars {
    parts: Vec<Part>,
    options: Options,
    target: RefCell<Option<String>>,
    text: RefCell<String>,
    events: Events,
    /// When the drag began, until the first move.
    began: Cell<Option<Instant>>,
}

define_class!(
    #[unsafe(super(NSObject))]
    #[thread_kind = MainThreadOnly]
    #[name = "SpellbookDragSource"]
    #[ivars = Ivars]
    struct Source;

    unsafe impl NSObjectProtocol for Source {}

    unsafe impl NSDraggingSource for Source {
        #[unsafe(method(draggingSession:sourceOperationMaskForDraggingContext:))]
        fn mask(&self, _: &NSDraggingSession, context: NSDraggingContext) -> NSDragOperation {
            // A drop back on Spellbook does nothing.
            if context == NSDraggingContext::OutsideApplication {
                NSDragOperation::Copy
            } else {
                NSDragOperation::None
            }
        }

        // The text depends on the app below the pointer, so refresh it while the card moves.
        #[unsafe(method(draggingSession:movedToPoint:))]
        fn moved(&self, session: &NSDraggingSession, _: NSPoint) {
            let ivars = self.ivars();
            let point = pointer();
            let target = app_at(point);
            if let Some(began) = ivars.began.take() {
                eprintln!("the drag moved after {} ms", began.elapsed().as_millis());
            }
            let text = compose(
                &ivars.parts,
                Target::from_bundle_id(target.as_deref()),
                ivars.options,
            );
            ivars.target.replace(target);
            if *ivars.text.borrow() != text {
                write(&session.draggingPasteboard(), &text);
                ivars.text.replace(text);
            }
            (ivars.events.moved)(point);
        }

        #[unsafe(method(draggingSession:endedAtPoint:operation:))]
        fn ended(&self, _: &NSDraggingSession, _: NSPoint, operation: NSDragOperation) {
            let ivars = self.ivars();
            if operation == NSDragOperation::None {
                eprintln!("no app took the card: {:?}", ivars.target.borrow());
            }
            let target = ivars.target.borrow().clone().unwrap_or_default();
            (ivars.events.ended)(
                (operation != NSDragOperation::None).then_some(target),
                pointer(),
            );
        }
    }
);

fn write(pasteboard: &NSPasteboard, text: &str) {
    pasteboard.clearContents();
    pasteboard.setString_forType(&NSString::from_str(text), unsafe { NSPasteboardTypeString });
}

#[cfg(not(feature = "e2e"))]
pub fn copy(text: &str) {
    write(&NSPasteboard::generalPasteboard(), text);
}

pub fn pointer() -> Point {
    let point = CGEvent::location(CGEvent::new(None).as_deref());
    (point.x, point.y)
}

/// Bundle id of the front window's app at a point. Needs no permission.
fn app_at(point: Point) -> Option<String> {
    let list = CGWindowListCopyWindowInfo(
        CGWindowListOption::OptionOnScreenOnly | CGWindowListOption::ExcludeDesktopElements,
        0,
    )?;
    // CFArray and CFDictionary are toll-free bridged to the Foundation classes.
    let list: &NSArray<NSDictionary<NSString, AnyObject>> = unsafe { &*(&raw const *list).cast() };
    let number = |d: &NSDictionary<NSString, AnyObject>, key: &str| {
        d.objectForKey(&NSString::from_str(key))
            .and_then(|v| v.downcast::<NSNumber>().ok())
            .map(|n| n.doubleValue())
    };
    // Front to back. Higher layers hold the menu bar, the Dock and the dragged image.
    let pid = list.iter().find_map(|window| {
        let bounds = window
            .objectForKey(&NSString::from_str("kCGWindowBounds"))?
            .downcast::<NSDictionary>()
            .ok()?;
        let bounds: &NSDictionary<NSString, AnyObject> =
            unsafe { &*Retained::as_ptr(&bounds).cast() };
        let (x, y) = (number(bounds, "X")?, number(bounds, "Y")?);
        let (w, h) = (number(bounds, "Width")?, number(bounds, "Height")?);
        let inside = (x..x + w).contains(&point.0) && (y..y + h).contains(&point.1);
        let visible = number(&window, "kCGWindowAlpha")? > 0.0
            && (0.0..20.0).contains(&number(&window, "kCGWindowLayer")?);
        (inside && visible).then(|| number(&window, "kCGWindowOwnerPID"))?
    })?;
    NSRunningApplication::runningApplicationWithProcessIdentifier(pid as i32)?
        .bundleIdentifier()
        .map(|id| id.to_string())
}

/// The first use of these system services is slow. Do it before the first drag.
pub fn warm_up() {
    app_at(pointer());
    NSPasteboard::pasteboardWithName(unsafe { NSPasteboardNameDrag }).changeCount();
}

/// Starts a drag from `view`. Must run on the main thread while the mouse button is down.
pub fn start(
    view: &NSView,
    parts: Vec<Part>,
    options: Options,
    png: Vec<u8>,
    size: (f64, f64),
    events: Events,
) -> Result<(), String> {
    let began = Instant::now();
    let mtm = MainThreadMarker::new().ok_or("not on the main thread")?;
    // AppKit ends a drag at once if it starts after the button is up.
    if NSEvent::pressedMouseButtons() & 1 == 0 {
        return Err("You released the card before the drag started. Try again.".into());
    }
    let window = view.window().ok_or("the window is closed")?;
    let content = window.contentView().ok_or("the window is empty")?;
    let image = NSImage::initWithData(NSImage::alloc(), &NSData::from_vec(png))
        .ok_or("the drag image is not a PNG")?;
    image.setSize(NSSize::new(size.0, size.1));

    let text = compose(&parts, Target::Other, options);
    let pointer = window.mouseLocationOutsideOfEventStream();
    let item = NSDraggingItem::initWithPasteboardWriter(
        NSDraggingItem::alloc(),
        &ProtocolObject::from_retained(NSString::from_str(&text)),
    );
    let origin = NSPoint::new(pointer.x - size.0 / 2., pointer.y - size.1 / 2.);
    unsafe {
        item.setDraggingFrame_contents(NSRect::new(origin, image.size()), Some(&image));
    }

    let timestamp = NSApplication::sharedApplication(mtm)
        .currentEvent()
        .map_or(0.0, |e| e.timestamp());
    let event = NSEvent::mouseEventWithType_location_modifierFlags_timestamp_windowNumber_context_eventNumber_clickCount_pressure(
        NSEventType::LeftMouseDragged,
        pointer,
        NSEventModifierFlags::empty(),
        timestamp,
        window.windowNumber(),
        None,
        0,
        1,
        1.0,
    )
    .ok_or("could not create the drag event")?;

    let source = Source::alloc(mtm).set_ivars(Ivars {
        parts,
        options,
        target: RefCell::default(),
        // Empty, so that the first move writes the text. Apps ignore a drag that has only
        // the text of the dragging item: CI showed that a text view never sees it.
        text: RefCell::default(),
        events,
        began: Cell::new(Some(began)),
    });
    let source: Retained<Source> = unsafe { msg_send![super(source), init] };
    content.beginDraggingSessionWithItems_event_source(
        &NSArray::from_retained_slice(&[item]),
        &event,
        ProtocolObject::from_ref(&*source),
    );
    // The age of the last mouse event shows how long the page and the picture took.
    eprintln!(
        "the drag started: {} ms in AppKit, last event {:.0} ms ago",
        began.elapsed().as_millis(),
        (NSProcessInfo::processInfo().systemUptime() - timestamp) * 1000.0
    );
    Ok(())
}
