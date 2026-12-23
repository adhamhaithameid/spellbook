import * as THREE from "three";
import { RoomEnvironment } from "three/addons/environments/RoomEnvironment.js";
import { Particles } from "./particles";
import { Ring } from "./ring";
import { Shade } from "./shade";
import type { CardStyle } from "./styles";

/**
 * A 3D space over the page. One unit is one CSS pixel on the plane z = 0,
 * so an element's position on the page is also its position here.
 */
export class World {
  readonly scene = new THREE.Scene();
  readonly fx = new Particles();
  readonly ring = new Ring();
  readonly shade = new Shade();
  readonly camera = new THREE.PerspectiveCamera(26, 1, 10, 9000);
  width = 1;
  height = 1;
  /** The part of the page where cards show. Light effects ignore it. */
  clip?: DOMRect;
  /** Draws one step. Returns true while something still moves. */
  step: (dt: number) => boolean = () => false;
  protected renderer: THREE.WebGLRenderer;
  private front = new THREE.Scene();
  private sun = new THREE.DirectionalLight();
  private ground: THREE.Mesh;
  private frame = 0;
  private timer = 0;
  /** Frames drawn since the start, and how many of them a timer had to start. */
  readonly drawn = { frames: 0, late: 0 };
  /**
   * An app window can be on screen while WebKit calls its page hidden.
   * The app sets this value. A web page leaves it empty.
   */
  shown?: boolean;
  private last = 0;
  private resizes: ResizeObserver;
  private pace = { frames: 0, time: -0.5 };
  private level = 0;
  /** The computer is too slow for movement, even with less detail. */
  still = false;
  /** Runs when the level of detail goes down. */
  onSlow = (_message: string) => {};

  constructor(
    readonly canvas: HTMLCanvasElement,
    shadows = true,
  ) {
    this.renderer = new THREE.WebGLRenderer({
      canvas,
      antialias: true,
      alpha: true,
      powerPreference: "high-performance",
    });
    this.renderer.autoClear = false;
    this.renderer.toneMapping = THREE.NeutralToneMapping;
    this.renderer.shadowMap.enabled = shadows;
    const pmrem = new THREE.PMREMGenerator(this.renderer);
    this.scene.environment = pmrem.fromScene(
      new RoomEnvironment(),
      0.04,
    ).texture;
    pmrem.dispose();

    this.sun.castShadow = shadows;
    this.sun.shadow.mapSize.set(1024, 1024);
    this.sun.shadow.radius = 7;
    this.sun.shadow.normalBias = 1;
    this.ground = new THREE.Mesh(
      new THREE.PlaneGeometry(6000, 6000),
      // The page shows through. The ground only catches shadows.
      new THREE.ShadowMaterial({ opacity: 0.3 }),
    );
    this.ground.receiveShadow = true;
    this.ground.position.z = -36;
    this.ground.visible = shadows;
    this.scene.add(this.sun, this.sun.target, this.ground);
    this.front.add(this.shade.mesh, this.ring.mesh, this.fx.points);

    this.resizes = new ResizeObserver(() => this.resize());
    this.resizes.observe(canvas);
    this.resize();
    canvas.addEventListener("webglcontextrestored", this.wake);
    document.addEventListener("visibilitychange", this.wake);
  }

  light(style: CardStyle) {
    this.sun.color.set(style.light.color);
    this.sun.intensity = style.light.key;
    this.scene.environmentIntensity = style.light.fill;
    this.ring.wear(style);
    this.wake();
  }

  /** Page position to 3D position. */
  at(x: number, y: number): [number, number] {
    return [x - this.width / 2, this.height / 2 - y];
  }

  private resize() {
    this.shape(this.canvas.clientWidth || 1, this.canvas.clientHeight || 1);
    this.renderer.setPixelRatio(this.ratio);
    this.renderer.setSize(this.width, this.height, false);
    this.wake();
  }

  private shape(width: number, height: number) {
    this.width = width;
    this.height = height;
    const { camera } = this;
    camera.aspect = width / height;
    camera.position.z =
      height / 2 / Math.tan(THREE.MathUtils.degToRad(camera.fov / 2));
    // A near plane close to the cards keeps the thin layers of a small card apart.
    camera.near = camera.position.z * 0.4;
    camera.updateProjectionMatrix();
    // From the side, so that a flat card does not reflect the sun into the camera.
    this.sun.position.set(-340, 460, 800);
    const box = this.sun.shadow.camera;
    box.left = -width / 2 - 60;
    box.right = width / 2 + 60;
    box.top = height / 2 + 60;
    box.bottom = -height / 2 - 60;
    box.near = 10;
    box.far = 2000;
    box.updateProjectionMatrix();
  }

  /** For a bug report: what the canvas really shows, not only what was asked of it. */
  get health() {
    const { frames, late } = this.drawn;
    const { width, height } = this.canvas;
    const lost = this.renderer.getContext().isContextLost();
    return `${frames} frames, ${late} from the timer, ${width} by ${height}, ${this.lit} lit points, page ${document.visibilityState}${lost ? ", CONTEXT LOST" : ""}`;
  }

  /** Counts points with colour in a sample of the last picture. */
  private lit = 0;
  private probe() {
    const gl = this.renderer.getContext();
    const { width, height } = this.canvas;
    const row = new Uint8Array(width * 4);
    let lit = 0;
    for (let i = 1; i < 16; i++) {
      const y = Math.floor((height * i) / 16);
      gl.readPixels(0, y, width, 1, gl.RGBA, gl.UNSIGNED_BYTE, row);
      for (let x = 3; x < row.length; x += 4) if ((row[x] ?? 0) > 8) lit++;
    }
    this.lit = Math.max(this.lit, lit);
  }

  private get visible() {
    return this.shown ?? !document.hidden;
  }

  wake = () => {
    if (this.frame || !this.visible) return;
    this.last = performance.now();
    this.next();
  };

  private next() {
    this.frame = requestAnimationFrame(this.tick);
    // WebKit can hold back animation frames for a window that it calls hidden.
    if (this.shown)
      this.timer = window.setTimeout(
        () => {
          cancelAnimationFrame(this.frame);
          this.drawn.late++;
          this.tick(performance.now());
          // After some late frames, the timer takes over at full speed.
        },
        this.drawn.late > 5 ? 16 : 90,
      );
  }

  /** Counts frames that follow each other. The first half second loads shaders. */
  private measure(dt: number) {
    const { pace } = this;
    pace.time += dt;
    if (pace.time <= 0) return;
    pace.frames++;
    if (pace.time < 1) return;
    const rate = pace.frames / pace.time;
    this.pace = { frames: 0, time: 0 };
    if (rate > 24 || this.level === 2) return;
    this.level++;
    if (this.level === 1) {
      this.sun.castShadow = this.ground.visible = false;
      this.resize();
    } else this.still = true;
    this.onSlow(
      `3D runs at ${rate.toFixed(1)} frames per second: ${this.still ? "movement is off" : "less detail"}`,
    );
  }

  private get ratio() {
    return this.level ? 1 : Math.min(devicePixelRatio, 2);
  }

  private tick = (now: number) => {
    // A long limit keeps the right speed on a slow computer.
    const dt = Math.min(Math.max(now - this.last, 0) / 1000, 0.4);
    this.measure(dt);
    this.last = now;
    this.frame = 0;
    this.drawn.frames++;
    clearTimeout(this.timer);
    const moving = this.step(dt);
    this.draw();
    if ((moving || this.fx.busy) && this.visible) this.next();
    else this.pace = { frames: 0, time: -0.2 };
  };

  private draw() {
    const { renderer, clip } = this;
    renderer.setScissorTest(false);
    renderer.clear();
    if (clip) {
      renderer.setScissor(
        clip.left,
        this.height - clip.bottom,
        clip.width,
        clip.height,
      );
      renderer.setScissorTest(true);
    }
    renderer.render(this.scene, this.camera);
    renderer.setScissorTest(false);
    this.fx.update(renderer.domElement.height);
    renderer.render(this.front, this.camera);
    // Reading is slow, so do it a few times only.
    if ([20, 40, 60].includes(this.drawn.frames)) this.probe();
  }

  /** Draws only `show` in a canvas of another size and returns it as a PNG. */
  photo(width: number, height: number, show: THREE.Object3D[]): string {
    const { renderer, scene, canvas } = this;
    const before = [this.width, this.height] as const;
    const hidden = scene.children.filter(
      (o) => o.visible && o !== this.sun && !show.includes(o),
    );
    for (const o of hidden) o.visible = false;
    renderer.setPixelRatio(2);
    renderer.setSize(width, height, false);
    this.shape(width, height);
    renderer.setScissorTest(false);
    renderer.clear();
    renderer.render(scene, this.camera);
    const png = canvas.toDataURL("image/png");
    for (const o of hidden) o.visible = true;
    renderer.setPixelRatio(this.ratio);
    renderer.setSize(before[0], before[1], false);
    this.shape(before[0], before[1]);
    this.draw();
    return png;
  }

  dispose() {
    cancelAnimationFrame(this.frame);
    clearTimeout(this.timer);
    this.frame = -1;
    this.resizes.disconnect();
    document.removeEventListener("visibilitychange", this.wake);
    this.canvas.removeEventListener("webglcontextrestored", this.wake);
    this.fx.dispose();
    this.ring.dispose();
    this.shade.dispose();
    this.scene.environment?.dispose();
    this.renderer.dispose();
    this.renderer.forceContextLoss();
  }
}

/** A damped spring. `goal` can change at any time and the speed carries over. */
export class Spring {
  velocity = 0;
  goal: number;
  constructor(public value = 0) {
    this.goal = value;
  }
  jump(value = this.goal) {
    this.value = this.goal = value;
    this.velocity = 0;
  }
  step(dt: number, stiffness: number, damping: number) {
    // Fixed small steps keep a stiff spring stable at every frame rate.
    const steps = Math.max(1, Math.ceil(dt / 0.004));
    for (let i = 0; i < steps; i++) {
      this.velocity +=
        ((stiffness * (this.goal - this.value) - damping * this.velocity) *
          dt) /
        steps;
      this.value += (this.velocity * dt) / steps;
    }
  }
}
