import * as THREE from "three";
import type { CardStyle } from "./styles";

const vertexShader = /* glsl */ `
  varying vec2 at;
  void main() {
    at = position.xy * 2.0;
    gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
  }
`;

const fragmentShader = /* glsl */ `
  uniform vec3 color;
  uniform float drawn; // 0 to 1: how much of the circle is written
  uniform float power;
  uniform float turn;
  uniform float corners;
  varying vec2 at;
  const float TAU = 6.2831853;

  float line(float d, float w) {
    float aa = fwidth(d);
    return (1.0 - smoothstep(w, w + aa, abs(d))) + 0.35 * exp(-abs(d) * 38.0);
  }
  // Distance to the edge of a regular shape with n corners.
  float shape(vec2 p, float n, float r, float spin) {
    float a = atan(p.x, p.y) + spin;
    float s = TAU / n;
    return cos(floor(0.5 + a / s) * s - a) * length(p) - r;
  }

  void main() {
    float r = length(at);
    if (r > 1.0) discard;
    float a = atan(at.y, at.x);
    float light = line(r - 0.9, 0.006) + line(r - 0.74, 0.004);
    // Marks between the two outer circles.
    float cell = fract((a + turn) / TAU * 48.0);
    float size = mod(floor((a + turn) / TAU * 48.0), 4.0) < 0.5 ? 0.055 : 0.025;
    light += step(abs(cell - 0.5), 0.1) * step(abs(r - 0.82), size);
    if (corners > 0.5) {
      float n = corners > 8.0 ? 4.0 : corners;
      float inner = 0.74 * cos(3.14159 / n);
      float copies = corners > 8.0 || corners < 3.5 ? 3.0 : 2.0;
      for (float i = 0.0; i < copies; i++)
        light += line(shape(at, n, inner, -turn * 0.7 + i * TAU / n / copies), 0.004);
      light += line(r - inner * 0.62, 0.004);
    }
    float written = smoothstep(0.0, 0.04, drawn * 1.04 - fract(a / TAU + 0.25));
    // The point that writes the circle is the brightest.
    float tip = drawn < 1.0 ? exp(-abs(drawn - fract(a / TAU + 0.25)) * 40.0) : 0.0;
    float glow = exp(-abs(r - 0.82) * 9.0) * 0.16;
    float alpha = clamp((light + glow) * written + light * tip, 0.0, 1.0) * power;
    if (alpha < 0.004) discard;
    vec3 c = mix(color, vec3(1.0), clamp(light * 0.35 + tip, 0.0, 0.8));
    // The page adds this to what is below. More colour than cover would go past white.
    c *= alpha;
    gl_FragColor = vec4(c, max(alpha * 0.55, max(c.r, max(c.g, c.b))));
  }
`;

/** The circle of light below a card while a spell loads. */
export class Ring {
  readonly mesh: THREE.Mesh;
  private uniforms = {
    color: { value: new THREE.Color() },
    drawn: { value: 0 },
    power: { value: 0 },
    turn: { value: 0 },
    corners: { value: 0 },
  };

  constructor() {
    this.mesh = new THREE.Mesh(
      new THREE.PlaneGeometry(1, 1),
      new THREE.ShaderMaterial({
        uniforms: this.uniforms,
        vertexShader,
        fragmentShader,
        transparent: true,
        depthTest: false,
        depthWrite: false,
        side: THREE.DoubleSide,
        blending: THREE.CustomBlending,
        blendSrc: THREE.OneFactor,
        blendDst: THREE.OneMinusSrcAlphaFactor,
      }),
    );
    this.mesh.visible = false;
  }

  wear(style: CardStyle) {
    this.uniforms.color.value.setStyle(
      style.ring.color,
      THREE.LinearSRGBColorSpace,
    );
    this.uniforms.corners.value = style.ring.shape;
  }

  set(state: { drawn: number; power: number; turn: number; size: number }) {
    this.uniforms.drawn.value = state.drawn;
    this.uniforms.power.value = state.power;
    this.uniforms.turn.value = state.turn;
    this.mesh.scale.setScalar(state.size);
    this.mesh.visible = state.power > 0.004;
  }

  dispose() {
    this.mesh.geometry.dispose();
    (this.mesh.material as THREE.Material).dispose();
  }
}
