import * as THREE from "three";
import { RoomEnvironment } from "three/addons/environments/RoomEnvironment.js";
import { CARDS, type CardData } from "./cards";
import {
  DIRECTIONS,
  type Direction,
  faceGeometry,
  H,
  outline,
  TEAR_Y,
  texture,
  W,
} from "./directions";

const $ = <T extends HTMLElement>(id: string) =>
  document.getElementById(id) as T;
const canvas = $<HTMLCanvasElement>("scene");
const target = $("target");
const message = $("message");
const motion = $<HTMLInputElement>("motion");
motion.checked = !matchMedia("(prefers-reduced-motion: reduce)").matches;

const renderer = new THREE.WebGLRenderer({
  canvas,
  antialias: true,
  alpha: true,
});
renderer.shadowMap.enabled = true;
renderer.toneMapping = THREE.NeutralToneMapping;
const scene = new THREE.Scene();
const camera = new THREE.PerspectiveCamera(30, 1, 0.1, 60);
scene.environment = new THREE.PMREMGenerator(renderer).fromScene(
  new RoomEnvironment(),
  0.04,
).texture;

const key = new THREE.DirectionalLight();
key.position.set(-4, 6, 9);
key.castShadow = true;
key.shadow.mapSize.set(2048, 2048);
key.shadow.radius = 6;
key.shadow.camera.left = key.shadow.camera.bottom = -7;
key.shadow.camera.right = key.shadow.camera.top = 7;
scene.add(key, key.target);

const ground = new THREE.Mesh(
  new THREE.PlaneGeometry(60, 60),
  // The page shows through. The ground only catches shadows.
  new THREE.ShadowMaterial({ opacity: 0.32 }),
);
ground.receiveShadow = true;
scene.add(ground);

class Spring {
  value = 0;
  velocity = 0;
  goal = 0;
  step(dt: number, k: number, d: number) {
    if (!motion.checked) {
      this.value = this.goal;
      this.velocity = 0;
      return;
    }
    this.velocity += (k * (this.goal - this.value) - d * this.velocity) * dt;
    this.value += this.velocity * dt;
  }
  get moving() {
    return (
      Math.abs(this.velocity) > 0.002 ||
      Math.abs(this.goal - this.value) > 0.001
    );
  }
}

/** One card, or the leader of a stack. */
class Card {
  group = new THREE.Group();
  x = new Spring();
  y = new Spring();
  z = new Spring();
  turn = new Spring(); // around z
  pitch = new Spring(); // around x
  yaw = new Spring(); // around y
  under: Card[] = [];
  leader?: Card;
  stub?: THREE.Object3D;
  hole?: THREE.Object3D;
  join?: THREE.Object3D;
  burn = { value: 0 };
  casting = -1;
  springs = [this.x, this.y, this.z, this.turn, this.pitch, this.yaw];
  constructor(readonly data: CardData) {}
}

let direction = DIRECTIONS[0] as Direction;
let cards: Card[] = [];
let held: Card | undefined;
let hovered: Card | undefined;
let embers: { points: THREE.Points; velocity: Float32Array } | undefined;
const grab = new THREE.Vector2();
const pointer = new THREE.Vector2(9, 9);
const ray = new THREE.Raycaster();
const HELD_Z = 1.1;

function build(card: Card) {
  const d = direction;
  const map = texture((c, w, h) => d.draw(c, card.data, w, h), true);
  const face = new THREE.MeshPhysicalMaterial({ ...d.face, map });
  const edge = new THREE.MeshPhysicalMaterial(d.edge);
  const back = new THREE.MeshPhysicalMaterial({ ...d.face, color: d.back });
  if (d.cast === "embers")
    for (const m of [face, edge, back]) dissolve(m, card.burn);
  const foil =
    d.foil &&
    new THREE.MeshPhysicalMaterial({
      ...d.foil.material,
      envMapIntensity: 2.4,
      alphaMap: texture((c, w, h) => {
        c.fillStyle = "#000";
        c.fillRect(0, 0, w, h);
        d.foil?.draw(c, card.data, w, h);
      }, false),
      alphaTest: 0.5,
      polygonOffset: true,
      polygonOffsetFactor: -2,
    });

  const piece = (shape: THREE.Shape) => {
    const part = new THREE.Group();
    const bevel = Math.min(d.depth * 0.3, 0.012);
    const body = new THREE.Mesh(
      new THREE.ExtrudeGeometry(shape, {
        depth: d.depth - bevel * 2,
        bevelSize: bevel,
        bevelThickness: bevel,
        bevelOffset: -bevel,
        bevelSegments: 2,
        curveSegments: 10,
      }).translate(0, 0, bevel),
      edge,
    );
    body.castShadow = body.receiveShadow = true;
    const front = new THREE.Mesh(faceGeometry(shape), face);
    front.position.z = d.depth + 0.001;
    front.receiveShadow = true;
    const rear = new THREE.Mesh(faceGeometry(shape), back);
    rear.rotation.y = Math.PI;
    rear.position.z = -0.001;
    part.add(body, front, rear);
    if (foil) {
      const shine = new THREE.Mesh(faceGeometry(shape), foil);
      shine.position.z = d.depth + 0.002;
      part.add(shine);
    }
    return part;
  };

  if (d.outline === "ticket") {
    card.group.add(piece(outline("ticket", H / 2, TEAR_Y)));
    card.stub = piece(outline("ticket", TEAR_Y, -H / 2));
    card.group.add(card.stub);
  } else card.group.add(piece(outline(d.outline)));
  if (d.extra === "wax") card.group.add(wax(card));
  if (d.cast === "punch") {
    card.hole = new THREE.Mesh(
      new THREE.CircleGeometry(0.075, 32),
      new THREE.MeshBasicMaterial({ color: d.ground }),
    );
    card.hole.position.set(W / 2 - 0.16, -H / 2 + 0.16, d.depth + 0.003);
    card.hole.visible = false;
    card.group.add(card.hole);
  }
  if (d.join !== "none") {
    card.join = d.join === "clip" ? clip() : ribbon();
    card.join.visible = false;
    card.group.add(card.join);
  }
  card.group.traverse((o) => {
    o.userData.card = card;
  });
  scene.add(card.group);
}

/** Burns a material away along a noisy edge while `amount` goes from 0 to 1. */
function dissolve(material: THREE.Material, amount: { value: number }) {
  material.side = THREE.DoubleSide;
  material.onBeforeCompile = (shader) => {
    shader.uniforms.burn = amount;
    shader.vertexShader = shader.vertexShader
      .replace("#include <common>", "#include <common>\nvarying vec2 vCard;")
      .replace(
        "#include <begin_vertex>",
        "#include <begin_vertex>\nvCard = position.xy;",
      );
    shader.fragmentShader = shader.fragmentShader
      .replace(
        "#include <common>",
        `#include <common>
        varying vec2 vCard; uniform float burn;
        float h2(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
        float n2(vec2 p){ vec2 i = floor(p), f = fract(p); f = f*f*(3.0-2.0*f);
          return mix(mix(h2(i), h2(i+vec2(1,0)), f.x), mix(h2(i+vec2(0,1)), h2(i+vec2(1,1)), f.x), f.y); }`,
      )
      .replace(
        "#include <opaque_fragment>",
        `float line = (vCard.y + 1.05) / 2.1 * 0.7 + 0.3 * (0.6 * n2(vCard * 5.0) + 0.4 * n2(vCard * 17.0));
        float left = line - burn * 1.15;
        if (burn > 0.0 && left < 0.0) discard;
        if (burn > 0.0) {
          outgoingLight *= smoothstep(0.02, 0.16, left);
          outgoingLight += vec3(3.2, 0.85, 0.12) * smoothstep(0.05, 0.0, left);
        }
        #include <opaque_fragment>`,
      );
  };
}

function wax(card: Card) {
  const geometry = new THREE.SphereGeometry(0.17, 40, 24);
  const p = geometry.getAttribute("position");
  for (let i = 0; i < p.count; i++) {
    const a = Math.atan2(p.getY(i), p.getX(i));
    const wobble =
      1 + 0.09 * Math.sin(a * 3 + card.data.index * 2) + 0.05 * Math.sin(a * 7);
    const r = Math.hypot(p.getX(i), p.getY(i));
    // A stamp leaves a flat centre with a raised rim.
    const z = p.getZ(i) * 0.3 * (r < 0.1 ? 0.62 : 1);
    p.setXYZ(i, p.getX(i) * wobble, p.getY(i) * wobble, z);
  }
  geometry.computeVertexNormals();
  const material = new THREE.MeshPhysicalMaterial({
    color: "#8e1f16",
    roughness: 0.38,
    clearcoat: 0.5,
    clearcoatRoughness: 0.3,
  });
  dissolve(material, card.burn);
  const seal = new THREE.Mesh(geometry, material);
  seal.position.set(W / 2 - 0.26, -H / 2 + 0.26, direction.depth);
  seal.castShadow = true;
  return seal;
}

function clip() {
  const group = new THREE.Group();
  const steel = new THREE.MeshStandardMaterial({
    color: "#22211f",
    metalness: 0.6,
    roughness: 0.42,
  });
  const wire = new THREE.MeshStandardMaterial({
    color: "#d5d3cd",
    metalness: 1,
    roughness: 0.25,
  });
  const side = new THREE.Shape();
  side.moveTo(0, -0.05);
  side.lineTo(0.17, 0.02);
  side.lineTo(0.17, 0.05);
  side.lineTo(0, 0.24);
  side.lineTo(-0.02, 0.24);
  side.closePath();
  const body = new THREE.Mesh(
    new THREE.ExtrudeGeometry(side, { depth: 0.52, bevelEnabled: false }),
    steel,
  );
  body.rotation.set(0, Math.PI / 2, Math.PI / 2, "ZYX");
  body.position.set(0.26, H / 2 - 0.07, 0.05);
  body.castShadow = true;
  const curve = new THREE.CatmullRomCurve3(
    (
      [
        [-0.15, 0],
        [-0.1, -0.28],
        [-0.12, -0.42],
        [0, -0.5],
        [0.12, -0.42],
        [0.1, -0.28],
        [0.15, 0],
      ] as const
    ).map(([x, y]) => new THREE.Vector3(x, y, 0)),
  );
  const loop = new THREE.Mesh(
    new THREE.TubeGeometry(curve, 50, 0.014, 8),
    wire,
  );
  // The handle folds up, so that the title below stays readable.
  loop.rotation.z = Math.PI;
  loop.position.set(0, H / 2 + 0.08, 0.14);
  loop.castShadow = true;
  group.add(body, loop);
  return group;
}

function ribbon() {
  const band = new THREE.Mesh(
    new THREE.BoxGeometry(W + 0.05, 0.13, direction.depth + 0.05),
    new THREE.MeshPhysicalMaterial({
      color: "#7b1f1a",
      roughness: 0.55,
      sheen: 1,
      sheenColor: "#d6695c",
    }),
  );
  band.position.set(0, -0.35, direction.depth / 2);
  band.castShadow = true;
  return band;
}

/** Where each card rests: a fan at the bottom of the view. */
function home(card: Card) {
  const i = card.data.index - 2;
  const spread = Math.min(1.42, (view.width - W) / 4.4);
  card.x.goal = i * spread;
  card.y.goal = view.bottom + 1.95 - i * i * 0.05;
  card.z.goal = 0.02 + card.data.index * (direction.depth + 0.004);
  card.turn.goal = -i * 0.045;
  card.pitch.goal = card.yaw.goal = 0;
}

const view = { width: 10, bottom: -3 };
function resize() {
  const { innerWidth: w, innerHeight: h } = window;
  renderer.setPixelRatio(Math.min(devicePixelRatio, 2));
  renderer.setSize(w, h, false);
  camera.aspect = w / h;
  camera.position.set(0, 0, Math.max(12, 15.5 / camera.aspect));
  camera.updateProjectionMatrix();
  const half =
    Math.tan(THREE.MathUtils.degToRad(camera.fov / 2)) * camera.position.z;
  view.width = half * camera.aspect * 2;
  view.bottom = -half;
  for (const card of cards) if (card !== held && !card.leader) home(card);
  wake();
}

function choose(next: Direction) {
  for (const card of cards) {
    scene.remove(card.group);
    card.group.traverse((o) => {
      if (o instanceof THREE.Mesh) {
        o.geometry.dispose();
        const m = o.material as THREE.MeshPhysicalMaterial;
        m.map?.dispose();
        m.alphaMap?.dispose();
        m.dispose();
      }
    });
  }
  direction = next;
  held = hovered = undefined;
  const dark =
    new THREE.Color(next.ground).getHSL({ h: 0, s: 0, l: 0 }).l < 0.46;
  document.body.style.setProperty("--ground", next.ground);
  document.body.style.setProperty("--on-ground", dark ? "#f3ecdf" : "#23201b");
  key.color.set(next.light.color);
  key.intensity = next.light.key;
  scene.environmentIntensity = next.light.fill;
  $("name").textContent = next.name;
  $("idea").textContent = next.idea;
  for (const tab of $("tabs").children)
    if (tab.id === next.id) tab.setAttribute("aria-current", "true");
    else tab.removeAttribute("aria-current");
  cards = CARDS.map((data) => new Card(data));
  for (const card of cards) {
    build(card);
    home(card);
    for (const s of card.springs) s.value = s.goal;
    if (motion.checked) card.y.value -= 1.2 + card.data.index * 0.25;
  }
  wake();
}

const stackOf = (card: Card) => [card, ...card.under];

function release(card: Card) {
  for (const member of stackOf(card)) {
    member.leader = undefined;
    if (member.join) member.join.visible = false;
    home(member);
  }
  card.under = [];
}

function cast(card: Card) {
  const all = stackOf(card);
  message.textContent = all.map((c) => c.data.cast).join("\n");
  if (!motion.checked) {
    release(card);
    wake();
    return;
  }
  all.forEach((c, i) => {
    c.casting = -i * 0.09;
  });
  if (direction.cast === "embers") spark(card);
  wake();
}

function spark(card: Card) {
  if (embers) scene.remove(embers.points);
  const count = 160;
  const position = new Float32Array(count * 3);
  const velocity = new Float32Array(count * 3);
  for (let i = 0; i < count; i++) {
    position[i * 3] = card.x.value + (Math.random() - 0.5) * W;
    position[i * 3 + 1] = card.y.value + (Math.random() - 0.5) * H;
    position[i * 3 + 2] = card.z.value + 0.1;
    velocity[i * 3] = (Math.random() - 0.5) * 0.9;
    velocity[i * 3 + 1] = 0.5 + Math.random() * 1.6;
    velocity[i * 3 + 2] = Math.random() * 0.8;
  }
  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute("position", new THREE.BufferAttribute(position, 3));
  const points = new THREE.Points(
    geometry,
    new THREE.PointsMaterial({
      color: "#ff9a3c",
      size: 0.035,
      transparent: true,
      blending: THREE.AdditiveBlending,
      depthWrite: false,
      toneMapped: false,
    }),
  );
  scene.add(points);
  embers = { points, velocity };
}

const smooth = (t: number, a: number, b: number) =>
  THREE.MathUtils.smoothstep(t, a, b);

/** Plays the cast on top of the springs. Returns true when it is done. */
function playCast(card: Card, t: number): boolean {
  const g = card.group;
  switch (direction.cast) {
    case "embers":
      card.burn.value = smooth(t, 0, 0.9);
      if (t < 0.95) return false;
      card.burn.value = 0;
      break;
    case "sweep": {
      const go = smooth(t, 0.12, 0.6);
      g.rotation.y += Math.sin(smooth(t, 0, 0.4) * Math.PI) * 0.7;
      g.position.y += go * 0.5;
      g.scale.setScalar(1 - go);
      if (t < 0.62) return false;
      break;
    }
    case "flip":
      g.rotation.y += smooth(t, 0, 0.75) * Math.PI;
      g.position.z += Math.sin(smooth(t, 0, 0.75) * Math.PI) * 0.8;
      g.scale.setScalar(1 - smooth(t, 0.8, 1.05));
      if (t < 1.08) return false;
      break;
    case "punch":
      g.position.z -= Math.sin(smooth(t, 0, 0.18) * Math.PI) * 0.9;
      if (t > 0.09 && card.hole) card.hole.visible = true;
      if (t < 0.34) return false;
      break;
    case "tear": {
      const stub = card.stub;
      if (stub) {
        const open = smooth(t, 0, 0.22);
        const fall = Math.max(0, t - 0.2);
        // Turn around the right end of the tear line, as a hand tears paper.
        const a = open * -0.42 - fall * 1.6;
        const px = W / 2;
        stub.rotation.set(fall * 2.2, 0, a);
        stub.position.set(
          px - (px * Math.cos(a) - TEAR_Y * Math.sin(a)) + fall * 0.5,
          TEAR_Y - (px * Math.sin(a) + TEAR_Y * Math.cos(a)) - fall * fall * 9,
          open * 0.12 + fall * 0.4,
        );
      }
      if (t < 0.85) return false;
      if (stub) {
        stub.position.set(0, 0, 0);
        stub.rotation.set(0, 0, 0);
      }
    }
  }
  g.scale.setScalar(1);
  return true;
}

function overTarget(card: Card) {
  const p = new THREE.Vector3(card.x.goal, card.y.goal, HELD_Z).project(camera);
  const x = ((p.x + 1) / 2) * innerWidth;
  const y = ((1 - p.y) / 2) * innerHeight;
  const r = target.getBoundingClientRect();
  return (
    (x > r.left && x < r.right && y < r.bottom + 60) ||
    (pointerPx.x > r.left && pointerPx.x < r.right && pointerPx.y < r.bottom)
  );
}

const plane = new THREE.Plane(new THREE.Vector3(0, 0, 1), -HELD_Z);
const point = new THREE.Vector3();
const pointerPx = new THREE.Vector2();
function track(event: MouseEvent) {
  pointerPx.set(event.clientX, event.clientY);
  pointer.set(
    (event.clientX / innerWidth) * 2 - 1,
    1 - (event.clientY / innerHeight) * 2,
  );
  ray.setFromCamera(pointer, camera);
}

function pick(): Card | undefined {
  const hit = ray.intersectObjects(
    cards.filter((c) => c.casting === -1 && c !== held).map((c) => c.group),
  )[0];
  return hit?.object.userData.card as Card | undefined;
}

function hover(card: Card | undefined) {
  const next = card?.leader ?? card;
  if (next === hovered) return;
  if (hovered && hovered !== held && hovered.casting === -1) home(hovered);
  hovered = next;
  if (next && next !== held) {
    home(next);
    next.z.goal = 0.55;
    next.y.goal += 0.22;
    next.turn.goal = 0;
  }
  canvas.style.cursor = next ? "grab" : "default";
  wake();
}

canvas.addEventListener("pointermove", (event) => {
  track(event);
  if (held) {
    if (ray.ray.intersectPlane(plane, point)) {
      held.x.goal = point.x - grab.x;
      held.y.goal = point.y - grab.y;
    }
    target.classList.toggle("over", overTarget(held));
  } else {
    hover(pick());
    if (hovered) {
      // The card leans to the pointer, so the light moves over its surface.
      hovered.yaw.goal = THREE.MathUtils.clamp(
        (ray.ray.at(11.5, point).x - hovered.x.value) * 0.28,
        -0.3,
        0.3,
      );
      hovered.pitch.goal = THREE.MathUtils.clamp(
        -(point.y - hovered.y.value) * 0.2,
        -0.3,
        0.3,
      );
    }
  }
  wake();
});
canvas.addEventListener("pointerdown", (event) => {
  track(event);
  const found = pick();
  const card = found?.leader ?? found;
  if (!card || card.casting !== -1) return;
  canvas.setPointerCapture(event.pointerId);
  held = card;
  canvas.style.cursor = "grabbing";
  ray.ray.intersectPlane(plane, point);
  grab.set(point.x - card.x.value, point.y - card.y.value);
  grab.clampLength(0, 0.9);
  card.x.goal = point.x - grab.x;
  card.y.goal = point.y - grab.y;
  card.z.goal = HELD_Z;
  card.turn.goal = card.pitch.goal = card.yaw.goal = 0;
  wake();
});
const drop = () => {
  const card = held;
  if (!card) return;
  held = undefined;
  hovered = undefined;
  target.classList.remove("over");
  canvas.style.cursor = "default";
  if (overTarget(card)) return cast(card);
  const below = cards.find(
    (c) =>
      c !== card &&
      !c.leader &&
      c.casting === -1 &&
      Math.abs(c.x.value - card.x.goal) < W * 0.5 &&
      Math.abs(c.y.value - card.y.goal) < H * 0.5,
  );
  if (below) {
    // The dropped card goes on top and leads the stack.
    card.under.push(...stackOf(below));
    below.under = [];
    for (const c of card.under) {
      c.leader = card;
      if (c.join) c.join.visible = false;
    }
    if (card.join) card.join.visible = true;
  }
  home(card);
  wake();
};
canvas.addEventListener("pointerup", drop);
canvas.addEventListener("pointercancel", drop);
canvas.addEventListener("dblclick", (event) => {
  track(event);
  const found = pick();
  if (found) release(found.leader ?? found);
  wake();
});
canvas.addEventListener("pointerleave", () => !held && hover(undefined));

let running = false;
let last = 0;
let frames = 0;
let since = 0;
function wake() {
  if (running) return;
  running = true;
  last = performance.now();
  frames = 0;
  since = last;
  requestAnimationFrame(tick);
}

function tick(now: number) {
  const elapsed = Math.min((now - last) / 1000, 0.05);
  last = now;
  // Fixed small steps keep a stiff spring stable at every frame rate.
  const steps = Math.max(1, Math.ceil(elapsed / 0.002));
  const { stiffness, damping } = direction.spring;
  let busy = held !== undefined;
  for (const card of cards) {
    if (card.leader) {
      const leader = card.leader;
      const n = leader.under.indexOf(card) + 1;
      card.x.goal = leader.x.value + n * 0.09;
      card.y.goal = leader.y.value + n * 0.09;
      card.z.goal = leader.z.goal - n * (direction.depth + 0.01);
      card.turn.goal = leader.turn.value - n * 0.02;
      card.pitch.goal = leader.pitch.value;
      card.yaw.goal = leader.yaw.value;
      leader.z.goal = Math.max(
        leader.z.goal,
        leader.under.length * (direction.depth + 0.012) + 0.12,
      );
    }
    const follow = card.leader ? 2.2 : 1;
    for (let i = 0; i < steps; i++)
      for (const s of card.springs) {
        // Lift first, so that a moving card never cuts through its neighbours.
        const k = s === card.z ? 5 : follow;
        s.step(elapsed / steps, stiffness * k, damping * Math.sqrt(k));
      }
    const lifted = THREE.MathUtils.clamp((card.z.value - 0.45) / 0.5, 0, 1);
    const lean = card === held && motion.checked ? 0.045 * lifted : 0;
    card.group.position.set(card.x.value, card.y.value, card.z.value);
    card.group.rotation.set(
      card.pitch.value -
        THREE.MathUtils.clamp(card.y.velocity * lean, -0.5, 0.5),
      card.yaw.value + THREE.MathUtils.clamp(card.x.velocity * lean, -0.6, 0.6),
      card.turn.value,
    );
    if (card.casting !== -1) {
      busy = true;
      card.casting += elapsed;
      if (card.casting > 0 && playCast(card, card.casting)) {
        card.casting = -1;
        if (stackOf(card.leader ?? card).every((c) => c.casting === -1))
          release(card.leader ?? card);
      }
    }
    busy ||= card.springs.some((s) => s.moving);
  }
  if (embers) {
    const { points, velocity } = embers;
    const p = points.geometry.getAttribute("position");
    for (let i = 0; i < p.count * 3; i++)
      (p.array as Float32Array)[i] =
        (p.array[i] ?? 0) + (velocity[i] ?? 0) * elapsed;
    p.needsUpdate = true;
    const material = points.material as THREE.PointsMaterial;
    material.opacity -= elapsed / 1.3;
    busy = true;
    if (material.opacity <= 0) {
      scene.remove(points);
      points.geometry.dispose();
      material.dispose();
      embers = undefined;
    }
  }
  renderer.render(scene, camera);
  frames++;
  if (now - since > 500) {
    $("rate").textContent =
      `${Math.round((frames * 1000) / (now - since))} frames per second`;
    frames = 0;
    since = now;
  }
  running = busy;
  if (busy) requestAnimationFrame(tick);
}

for (const d of DIRECTIONS) {
  const tab = document.createElement("button");
  tab.type = "button";
  tab.id = d.id;
  tab.textContent = d.name;
  tab.onclick = () => {
    history.replaceState(null, "", `#${d.id}`);
    choose(d);
  };
  $("tabs").append(tab);
}
for (const data of CARDS) {
  const item = document.createElement("li");
  const button = document.createElement("button");
  button.type = "button";
  button.textContent = `Cast ${data.title}`;
  button.onfocus = () => hover(cards[data.index]);
  button.onblur = () => hover(undefined);
  button.onclick = () => {
    const card = cards[data.index];
    if (card && card.casting === -1) cast(card.leader ?? card);
  };
  item.append(button);
  $("keys").append(item);
}
$("clear").onclick = () => {
  message.textContent = "Drop a card here";
};
motion.onchange = wake;
addEventListener("resize", resize);
resize();
choose(DIRECTIONS.find((d) => `#${d.id}` === location.hash) ?? direction);
