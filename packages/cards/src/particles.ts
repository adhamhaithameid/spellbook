import * as THREE from "three";

/** What a particle looks like. The numbers match the shader. */
export const LOOK = {
  spark: 0,
  ember: 1,
  paper: 2,
  glint: 3,
  glow: 4,
  word: 5,
};

export interface Particle {
  x: number;
  y: number;
  z?: number;
  vx?: number;
  vy?: number;
  vz?: number;
  color: THREE.Color;
  size: number;
  life: number;
  delay?: number;
  look?: number;
  /** Air resistance, per second. */
  drag?: number;
  /** Pixels per second squared, down. */
  gravity?: number;
}

const COUNT = 14_000;

const vertexShader = /* glsl */ `
  attribute vec3 speed;
  attribute vec3 tint;
  attribute vec4 span;  // birth, life, size, look
  attribute vec2 force; // drag, gravity
  uniform float now;
  uniform float pixels;
  varying vec3 vTint;
  varying float vAge;
  varying float vLook;
  varying vec3 vSpin;

  void main() {
    float t = now - span.x;
    float age = t / span.y;
    vAge = age;
    vTint = tint;
    vLook = span.w;
    if (t < 0.0 || age >= 1.0) {
      gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
      gl_PointSize = 0.0;
      return;
    }
    // The path is a formula, so the CPU does no work for a particle in flight.
    float slow = force.x > 0.001 ? (1.0 - exp(-force.x * t)) / force.x : t;
    vec3 at = position + speed * slow;
    at.y -= force.y * (force.x > 0.001 ? (t - slow) / force.x : 0.5 * t * t);
    float seed = fract(sin(dot(position.xy + speed.xy, vec2(12.9898, 78.233))) * 43758.5);
    if (span.w > 0.5 && span.w < 2.5) {
      at.x += sin(t * (3.0 + seed * 4.0) + seed * 6.28) * 7.0 * min(t, 1.0);
      at.z += cos(t * (2.0 + seed * 3.0) + seed * 6.28) * 7.0 * min(t, 1.0);
    }
    float spin = seed * 6.28 + t * (seed - 0.5) * 14.0;
    vSpin = vec3(cos(spin), sin(spin), abs(cos(t * (4.0 + seed * 7.0) + seed * 6.28)));
    if (span.w > 4.5) vSpin = vec3(span.z);
    vec4 view = modelViewMatrix * vec4(at, 1.0);
    gl_Position = projectionMatrix * view;
    float shrink = span.w > 3.5 ? 1.0 : span.w > 1.5 && span.w < 2.5 ? 1.0 - smoothstep(0.8, 1.0, age) : 1.0 - age * age;
    // One world unit is one CSS pixel on the plane z = 0.
    gl_PointSize = span.z * shrink * pixels * projectionMatrix[1][1] / -view.z;
  }
`;

const fragmentShader = /* glsl */ `
  varying vec3 vTint;
  varying float vAge;
  varying float vLook;
  varying vec3 vSpin;

  void main() {
    vec2 p = gl_PointCoord * 2.0 - 1.0;
    float d = length(p);
    vec3 color = vTint;
    float alpha;
    float add = 0.55; // light adds to what is behind it, paper covers it
    if (vLook < 1.5) {
      float core = exp(-d * d * 14.0);
      float halo = exp(-d * d * 3.5) * 0.4 * (1.0 - smoothstep(0.8, 1.0, d));
      color = mix(vTint, vec3(1.0), core * (1.0 - vAge) * 0.85);
      if (vLook > 0.5) color *= mix(vec3(1.0), vec3(0.9, 0.35, 0.15), vAge);
      alpha = clamp(core + halo, 0.0, 1.0) * (1.0 - vAge * vAge);
    } else if (vLook < 2.5) {
      vec2 q = vec2(p.x * vSpin.x - p.y * vSpin.y, p.x * vSpin.y + p.y * vSpin.x);
      q.y /= max(vSpin.z, 0.08);
      if (abs(q.x) > 0.6 || abs(q.y) > 0.42) discard;
      color *= 0.72 + 0.28 * vSpin.z;
      alpha = 1.0;
      add = 0.0;
    } else if (vLook > 4.5) {
      // A word of a text: a bar with round ends.
      vec2 q = abs(p) * vSpin.x * 0.5;
      float bar = length(vec2(max(q.x - (vSpin.x * 0.5 - 2.6), 0.0), q.y));
      alpha = (1.0 - smoothstep(1.7, 2.6, bar)) * (1.0 - vAge * vAge);
      color = mix(vec3(1.0), vTint, smoothstep(0.0, 0.5, vAge));
      add = 0.1;
    } else if (vLook < 3.5) {
      float star = exp(-abs(p.x) * 16.0) * (1.0 - abs(p.y)) + exp(-abs(p.y) * 16.0) * (1.0 - abs(p.x));
      star += exp(-d * d * 26.0);
      star *= 1.0 - smoothstep(0.7, 1.0, d);
      color = mix(vTint, vec3(1.0), clamp(star, 0.0, 1.0) * 0.6);
      alpha = clamp(star, 0.0, 1.0) * sin(vAge * 3.1416);
    } else {
      alpha = exp(-d * d * 4.0) * (1.0 - smoothstep(0.75, 1.0, d)) * pow(1.0 - vAge, 2.0) * 0.5;
    }
    if (alpha < 0.004) discard;
    // The page adds this to what is below. More colour than cover would go past white.
    color *= alpha;
    gl_FragColor = vec4(color, max(alpha * (1.0 - add), max(color.r, max(color.g, color.b))));
  }
`;

/** All sparks, embers, paper and stars in one draw call. */
export class Particles {
  readonly points: THREE.Points;
  private until = 0;
  private start = performance.now();
  private now = { value: 0 };
  private pixels = { value: 1 };
  private next = 0;
  private from = COUNT;
  private to = 0;
  private data = {
    position: new Float32Array(COUNT * 3),
    speed: new Float32Array(COUNT * 3),
    tint: new Float32Array(COUNT * 3),
    span: new Float32Array(COUNT * 4),
    force: new Float32Array(COUNT * 2),
  };

  constructor() {
    const geometry = new THREE.BufferGeometry();
    for (const [name, array] of Object.entries(this.data))
      geometry.setAttribute(
        name,
        new THREE.BufferAttribute(array, array.length / COUNT).setUsage(
          THREE.DynamicDrawUsage,
        ),
      );
    const material = new THREE.ShaderMaterial({
      uniforms: { now: this.now, pixels: this.pixels },
      vertexShader,
      fragmentShader,
      transparent: true,
      depthTest: false,
      depthWrite: false,
      blending: THREE.CustomBlending,
      blendSrc: THREE.OneFactor,
      blendDst: THREE.OneMinusSrcAlphaFactor,
    });
    this.points = new THREE.Points(geometry, material);
    this.points.frustumCulled = false;
  }

  /** Seconds. The first frame starts near zero, because the GPU has 32-bit floats. */
  clock() {
    return (performance.now() - this.start) / 1000;
  }

  get busy() {
    return this.clock() < this.until;
  }

  emit(p: Particle) {
    const i = this.next;
    this.next = (i + 1) % COUNT;
    this.from = Math.min(this.from, i);
    this.to = Math.max(this.to, i + 1);
    const { position, speed, tint, span, force } = this.data;
    const birth = this.clock() + (p.delay ?? 0);
    position.set([p.x, p.y, p.z ?? 0], i * 3);
    speed.set([p.vx ?? 0, p.vy ?? 0, p.vz ?? 0], i * 3);
    tint.set([p.color.r, p.color.g, p.color.b], i * 3);
    span.set([birth, p.life, p.size, p.look ?? LOOK.spark], i * 4);
    force.set([p.drag ?? 0, p.gravity ?? 0], i * 2);
    this.until = Math.max(this.until, birth + p.life);
  }

  /** `height` is the canvas height in device pixels. */
  update(height: number) {
    this.now.value = this.clock();
    this.pixels.value = height / 2;
    if (this.to > this.from) {
      for (const name of Object.keys(this.data)) {
        const a = this.points.geometry.getAttribute(
          name,
        ) as THREE.BufferAttribute;
        a.clearUpdateRanges();
        a.addUpdateRange(
          this.from * a.itemSize,
          (this.to - this.from) * a.itemSize,
        );
        a.needsUpdate = true;
      }
      this.from = COUNT;
      this.to = 0;
    }
  }

  clear() {
    this.data.span.fill(0);
    this.from = 0;
    this.to = COUNT;
    this.until = 0;
  }

  dispose() {
    this.points.geometry.dispose();
    (this.points.material as THREE.Material).dispose();
  }
}
