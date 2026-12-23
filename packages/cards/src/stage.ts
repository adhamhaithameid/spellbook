import { Aura } from "./aura";
import { CardModel } from "./card";
import type { CardData } from "./icons";
import { dusk, shadeNeeded } from "./shade";
import { Sound } from "./sound";
import { castSpell, join, shimmer } from "./spells";
import { type CardStyle, H, type StyleId, styleOf, W } from "./styles";
import { Spring, World } from "./world";

/** A 3D card that lies on an element of the page. */
export interface StageCard {
  data: CardData;
  element: HTMLElement;
  /** Place in a hand: 0 is the middle, negative is left. Leave out for a grid. */
  fan?: number;
  hand?: "left" | "right";
  /** Another style than the stage has. */
  style?: StyleId;
}

const HOVER = 90;
/** Seconds between two cards that are dealt. */
const DEAL = 0.045;
const CACHE = 40;
const DETAIL = 0.55;

class Actor {
  x = new Spring();
  y = new Spring();
  z = new Spring();
  turn = new Spring();
  pitch = new Spring();
  yaw = new Spring();
  size = new Spring(1);
  wait = 0;
  casting = -1;
  away = false;
  placed = false;
  phase = Math.random() * 6;
  box = { x: 0, y: 0, width: 1, height: 1 };
  constructor(
    public card: StageCard,
    public model?: CardModel,
  ) {}
  get springs() {
    const { x, y, z, turn, pitch, yaw, size } = this;
    return [x, y, z, turn, pitch, yaw, size];
  }
}

/**
 * Draws 3D cards on top of page elements. The elements stay in charge of the
 * layout, focus, clicks and names for screen readers. The canvas takes no input.
 */
export class Stage {
  private calm = false;
  readonly sound = new Sound();
  private world: World;
  private aura = new Aura();
  private energy = new Spring();
  private clipped = true;
  private style: CardStyle;
  private actors = new Map<string, Actor>();
  private cache = new Map<string, CardModel>();
  private hovered?: string;
  private pressed?: string;
  private pointer?: { x: number; y: number };
  private dealing = true;
  private nextSpark = 0;
  private spell = { x: 0, y: 0, time: 99 };
  private time = 0;

  constructor(
    canvas: HTMLCanvasElement,
    /** Moves with the cards when the page scrolls. */
    private container: HTMLElement,
    /** Cards show only inside this element. */
    private frame: HTMLElement,
    style: StyleId,
  ) {
    this.world = new World(canvas);
    this.style = styleOf(style);
    this.world.light(this.style);
    this.world.scene.add(this.aura.glow);
    this.world.step = this.step;
    // Any part of the page can scroll the cards.
    document.addEventListener("scroll", this.world.wake, {
      capture: true,
      passive: true,
    });
  }

  /** `true` stops every movement. The cards stay in 3D. */
  set reduced(value: boolean) {
    this.calm = value;
  }
  get reduced() {
    return this.calm || this.world.still;
  }

  /**
   * Tells the stage that its window is on the screen, or not.
   * A web page sets `undefined`, and then the browser decides.
   */
  set shown(value: boolean | undefined) {
    this.world.shown = value;
    this.world.wake();
  }

  /** For a bug report. */
  get health() {
    return this.world.health;
  }

  set onSlow(report: (message: string) => void) {
    this.world.onSlow = report;
  }

  setStyle(id: StyleId) {
    if (this.style.id === id) return;
    this.style = styleOf(id);
    for (const actor of this.actors.values()) this.undress(actor);
    this.world.light(this.style);
    this.deal();
  }

  wake() {
    this.world.wake();
  }

  /** Shows exactly these cards. A hand can reach out of its frame, a list cannot. */
  sync(cards: StageCard[]) {
    this.clipped = cards.every((c) => c.fan === undefined);
    const old = this.actors;
    this.actors = new Map(
      cards.map((card) => {
        const id = card.data.id;
        const actor = old.get(id) ?? new Actor(card);
        const before = actor.card;
        actor.card = card;
        if (
          before.data.title !== card.data.title ||
          before.data.text !== card.data.text
        )
          this.undress(actor);
        old.delete(id);
        return [id, actor];
      }),
    );
    for (const actor of old.values()) this.undress(actor);
    if (this.dealing) this.deal();
    this.world.wake();
  }

  /** Cards fly in from below, one after the other. */
  deal() {
    this.dealing = this.actors.size === 0;
    let i = 0;
    for (const actor of this.actors.values()) {
      actor.placed = false;
      actor.wait = 0.05 + Math.min(i++, 14) * DEAL;
    }
    this.world.wake();
  }

  hover(id?: string, x?: number, y?: number) {
    this.hovered = id;
    this.pointer = x === undefined || y === undefined ? undefined : { x, y };
    this.world.wake();
  }

  press(id?: string) {
    this.pressed = id;
    this.world.wake();
  }

  /** The system drags a picture of the card now, so the card itself is away. */
  lift(ids: string[]) {
    for (const id of ids) {
      const actor = this.actors.get(id);
      if (actor) actor.away = true;
    }
    this.pressed = undefined;
    this.world.wake();
  }

  /** Every card comes back to its place. */
  land() {
    for (const actor of this.actors.values()) {
      if (!actor.away) continue;
      actor.away = false;
      actor.z.value = 260;
      actor.size.value = 0.9;
    }
    this.world.wake();
  }

  /** Plays the spell at the card's place. */
  cast(id: string) {
    const actor = this.actors.get(id);
    if (!actor?.model || actor.casting >= 0) return;
    this.sound.cast(actor.model.style);
    if (this.reduced) return;
    actor.casting = 0;
    const [x, y] = this.world.at(actor.box.x, actor.box.y);
    this.spell = { x, y, time: 0 };
    castSpell(this.world.fx, actor.model.style, {
      x,
      y,
      top: this.world.height / 2,
      width: actor.box.width,
    });
    this.world.wake();
  }

  /** The card joins a stack. */
  join(id: string) {
    const actor = this.actors.get(id);
    if (!actor) return;
    this.sound.join();
    if (this.reduced) return;
    actor.z.velocity = 900;
    const [x, y] = this.world.at(actor.box.x, actor.box.y);
    join(this.world.fx, this.style, x, y);
    this.world.wake();
  }

  /** A picture of up to three stacked cards, for the system to drag. */
  photo(cards: CardData[], width: number, height: number, cardWidth: number) {
    const models = cards.slice(0, 3).map((data, i) => {
      const model = new CardModel(this.style, data, DETAIL);
      model.group.scale.setScalar(cardWidth / W);
      model.group.position.set(i * 7, i * 6, -i * 6);
      model.group.rotation.set(-0.1, 0.16, -0.05 - i * 0.035);
      this.world.scene.add(model.group);
      return model;
    });
    const png = this.world.photo(
      width,
      height,
      models.map((m) => m.group),
    );
    for (const model of models) model.dispose();
    return png;
  }

  dispose() {
    document.removeEventListener("scroll", this.world.wake, { capture: true });
    this.aura.dispose();
    for (const actor of this.actors.values()) actor.model?.dispose();
    for (const model of this.cache.values()) model.dispose();
    this.world.dispose();
  }

  private key(card: StageCard) {
    const { kind, title, text } = card.data;
    return [card.style ?? this.style.id, kind, title, text].join("\n");
  }

  private dress(actor: Actor) {
    const key = this.key(actor.card);
    const model =
      this.cache.get(key) ??
      new CardModel(
        actor.card.style ? styleOf(actor.card.style) : this.style,
        actor.card.data,
        DETAIL,
      );
    this.cache.delete(key);
    actor.model = model;
    this.world.scene.add(model.group);
  }

  private undress(actor: Actor) {
    const { model } = actor;
    if (!model) return;
    actor.model = undefined;
    actor.casting = -1;
    model.mend();
    if (this.aura.sheen.parent === model.group) {
      this.aura.sheen.removeFromParent();
      this.energy.jump(0);
    }
    model.group.removeFromParent();
    const { kind, title, text } = model.data;
    this.cache.set([model.style.id, kind, title, text].join("\n"), model);
    for (const [key, old] of this.cache) {
      if (this.cache.size <= CACHE) break;
      this.cache.delete(key);
      old.dispose();
    }
  }

  private step = (dt: number): boolean => {
    const { world, reduced } = this;
    this.time += dt;
    this.spell.time += dt;
    world.shade.set(
      this.spell.x,
      this.spell.y + 80,
      560,
      reduced ? 0 : dusk(this.spell.time) * shadeNeeded(),
    );
    const origin = this.container.getBoundingClientRect();
    const clip = this.frame.getBoundingClientRect();
    world.clip = this.clipped ? clip : undefined;
    const ready = this.hovered
      ? this.actors.get(this.hovered)?.card
      : undefined;
    let built = 0;
    let waiting = false;

    for (const [id, actor] of this.actors) {
      const { card } = actor;
      const box = card.element.getBoundingClientRect();
      const inside = box.bottom > clip.top - 40 && box.top < clip.bottom + 40;
      if (inside && !actor.model) {
        // A few cards per frame, so that typing stays smooth.
        if (built++ < 4) this.dress(actor);
        else waiting = true;
      }
      const { model } = actor;
      if (!model) continue;

      const over = id === this.hovered && !actor.away;
      const down = id === this.pressed;
      const place = card.fan;
      actor.x.goal = box.x + box.width / 2 - origin.x;
      actor.y.goal = box.y + box.height / 2 - origin.y;
      actor.z.goal = over ? HOVER : (place ?? 0) * 11;
      // Two hands lean to each other.
      const lean = card.hand === "left" ? 0.07 : card.hand ? -0.07 : 0;
      actor.turn.goal = over ? 0 : (place ?? 0) * -0.075 + lean;
      actor.size.goal = down ? 0.96 : 1;
      actor.pitch.goal = actor.yaw.goal = 0;
      if (place !== undefined) {
        actor.y.goal += over
          ? -16
          : place * place * 4.5 + place * lean * -box.width * 0.45;
        // The neighbours make room.
        if (ready?.fan !== undefined && ready.hand === card.hand && !over)
          actor.x.goal += Math.sign(place - ready.fan) * 14;
      }
      if (over && this.pointer && !reduced) {
        // The card leans to the pointer, so the light moves over its surface.
        actor.yaw.goal = ((this.pointer.x - box.x) / box.width - 0.5) * 0.75;
        actor.pitch.goal = ((this.pointer.y - box.y) / box.height - 0.5) * 0.6;
      }

      if (!actor.placed) {
        for (const spring of actor.springs) spring.jump();
        actor.placed = true;
        if (actor.wait > 0 && !reduced) {
          actor.y.value += clip.height;
          actor.z.value = 240;
          actor.turn.value = 0.5;
          actor.yaw.value = -1.4;
        } else if (!reduced) actor.size.value = 0.94;
      }
      if (reduced) for (const spring of actor.springs) spring.jump();
      else if (actor.wait > 0) actor.wait -= dt;
      else {
        const { stiffness, damping } = model.style.spring;
        for (const spring of actor.springs) spring.step(dt, stiffness, damping);
      }

      const scale = box.width / W;
      const bob = reduced ? 0 : Math.sin(this.time * 1.7 + actor.phase);
      const { group } = model;
      actor.box = {
        x: origin.x + actor.x.value,
        y: origin.y + actor.y.value,
        width: box.width,
        height: box.height,
      };
      const [x, y] = world.at(actor.box.x, actor.box.y);
      // A raised card stays above its element. Without this, perspective moves it out.
      const near = 1 - actor.z.value / world.camera.position.z;
      group.position.set(x * near, (y + bob * 1.6) * near, actor.z.value);
      group.rotation.set(
        actor.pitch.value + bob * 0.012,
        actor.yaw.value +
          (reduced ? 0 : Math.sin(this.time * 1.1 + actor.phase) * 0.035),
        actor.turn.value,
      );
      group.scale.setScalar(scale * actor.size.value);
      group.visible = inside && !actor.away;

      if (actor.casting >= 0) {
        actor.casting += dt;
        if (model.cast(actor.casting)) {
          actor.casting = -1;
          model.mend();
          actor.placed = false;
          actor.wait = 0.25;
        }
      }
    }

    // The card that is ready, or that is cast now, has energy around it.
    const lit =
      [...this.actors.values()].find((a) => a.casting >= 0) ??
      (this.hovered ? this.actors.get(this.hovered) : undefined);
    const on = lit?.model && !lit.away && lit.wait <= 0;
    this.energy.goal = on ? (lit.casting >= 0 ? 1.5 : 1) : 0;
    if (reduced) this.energy.jump();
    else this.energy.step(dt, 180, 22);
    if (on && lit.model) {
      this.aura.wear(lit.model.style);
      this.aura.follow(lit.model.group, lit.model.style.depth);
    }
    this.aura.set(Math.max(this.energy.value, 0), reduced ? 0.4 : this.time);

    if (!reduced && this.time > this.nextSpark) {
      const over = this.hovered ? this.actors.get(this.hovered) : undefined;
      const all = [...this.actors.values()].filter((a) => a.model && !a.away);
      const at = over ?? all[Math.floor(Math.random() * all.length)];
      if (at?.model && at.wait <= 0 && at.casting < 0) {
        const [x, y] = world.at(at.box.x, at.box.y);
        shimmer(world.fx, at.model.style, { ...at.box, x, y }, at === over);
      }
      this.nextSpark = this.time + (over ? 0.03 : 0.16);
    }
    return waiting || (!reduced && this.actors.size > 0);
  };
}

/** Card height for a width, for page layouts. */
export const cardHeight = (width: number) => (width * H) / W;
