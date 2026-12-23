import * as THREE from "three";
import { type CardStyle, H, W } from "./styles";

const quad = /* glsl */ `
  varying vec2 at;
  uniform vec2 box;
  void main() {
    at = position.xy * box;
    gl_Position = projectionMatrix * modelViewMatrix * vec4(at, 0.0, 1.0);
  }
`;
const noise = /* glsl */ `
  float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
  float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
  }
  // Distance to the edge of the card. Negative inside.
  float edge(vec2 p) {
    vec2 q = abs(p) - vec2(${(W / 2 - 0.08).toFixed(3)}, ${(H / 2 - 0.08).toFixed(3)});
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.08;
  }
`;

const glowShader = /* glsl */ `
  varying vec2 at;
  uniform float time;
  uniform float power;
  uniform vec3 color;
  uniform vec3 second;
  ${noise}
  void main() {
    float d = edge(at);
    if (d < -0.06) discard;
    d = max(d, 0.0);
    // Flames climb from the card. They are taller above it than below it.
    float rise = 0.7 + 0.5 * smoothstep(-1.0, 1.2, at.y);
    float flame = noise(vec2(at.x * 5.0, at.y * 3.0 - time * 2.6));
    flame = 0.6 * flame + 0.4 * noise(vec2(at.x * 11.0, at.y * 6.0 - time * 4.4));
    float reach = (0.06 + 0.3 * flame * flame * power) * rise;
    float light = exp(-d / reach) * (0.55 + 0.6 * flame);
    float rim = exp(-d * 46.0);
    float alpha = clamp(light + rim, 0.0, 1.0) * power;
    alpha *= 1.0 - smoothstep(0.45, 0.62, d);
    if (alpha < 0.004) discard;
    vec3 c = mix(mix(second, color, clamp(light * 1.3, 0.0, 1.0)), vec3(1.0), rim * 0.75);
    // The page adds this to what is below. More colour than cover would go past white.
    vec3 light3 = c * alpha;
    gl_FragColor = vec4(light3, max(alpha * 0.45, max(light3.r, max(light3.g, light3.b))));
  }
`;

const sheenShader = /* glsl */ `
  varying vec2 at;
  uniform float time;
  uniform float power;
  uniform vec3 color;
  uniform vec3 second;
  ${noise}
  void main() {
    float d = edge(at);
    if (d > -0.01) discard;
    // One band of light crosses the card, as on foil that turns in the hand.
    float along = at.x * 0.8 + at.y * 0.45;
    float band = exp(-pow((fract(time * 0.42) * 4.4 - 2.2 - along) * 3.4, 2.0));
    float stripes = 0.5 + 0.5 * sin(along * 26.0 + noise(at * 6.0) * 4.0);
    vec3 c = mix(color, second, stripes);
    float inner = exp(d * 14.0) * (0.35 + 0.15 * sin(time * 3.0));
    float light = (band * (0.3 + 0.3 * stripes) + inner) * power;
    gl_FragColor = vec4(mix(c, vec3(1.0), band * 0.5) * light, 0.0);
  }
`;

/** The energy around a card that is ready to be cast. */
export class Aura {
  /** Goes behind a card. */
  readonly glow: THREE.Mesh;
  /** Goes on the face of a card, as its child. */
  readonly sheen: THREE.Mesh;
  private uniforms = {
    time: { value: 0 },
    power: { value: 0 },
    color: { value: new THREE.Color() },
    second: { value: new THREE.Color() },
  };

  constructor() {
    const make = (box: [number, number], fragmentShader: string) => {
      const mesh = new THREE.Mesh(
        new THREE.PlaneGeometry(1, 1),
        new THREE.ShaderMaterial({
          uniforms: {
            ...this.uniforms,
            box: { value: new THREE.Vector2(...box) },
          },
          vertexShader: quad,
          fragmentShader,
          transparent: true,
          depthWrite: false,
          blending: THREE.CustomBlending,
          blendSrc: THREE.OneFactor,
          blendDst: THREE.OneMinusSrcAlphaFactor,
        }),
      );
      mesh.frustumCulled = false;
      mesh.visible = false;
      return mesh;
    };
    this.glow = make([W + 1.3, H + 1.3], glowShader);
    this.sheen = make([W, H], sheenShader);
  }

  wear(style: CardStyle) {
    const set = (color: THREE.Color, hex: string) =>
      color.setStyle(hex, THREE.LinearSRGBColorSpace);
    set(this.uniforms.color.value, style.sparks[0]);
    set(this.uniforms.second.value, style.sparks[1]);
  }

  set(power: number, time: number) {
    this.uniforms.power.value = power;
    this.uniforms.time.value = time;
    this.glow.visible = this.sheen.visible = power > 0.01;
  }

  /** Puts the glow behind a card and the sheen on it. */
  follow(card: THREE.Object3D, depth: number) {
    if (this.sheen.parent !== card) card.add(this.sheen);
    this.sheen.position.z = depth + 0.006;
    this.glow.position.copy(card.position);
    this.glow.position.z -= 3;
    this.glow.rotation.copy(card.rotation);
    this.glow.scale.copy(card.scale);
  }

  dispose() {
    for (const mesh of [this.glow, this.sheen]) {
      mesh.removeFromParent();
      mesh.geometry.dispose();
      (mesh.material as THREE.Material).dispose();
    }
  }
}
