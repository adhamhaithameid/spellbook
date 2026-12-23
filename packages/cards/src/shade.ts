import * as THREE from "three";

/**
 * A soft dark area behind the light effects. Fireworks need a dark sky,
 * and the app behind the overlay can be white.
 */
export class Shade {
  readonly mesh: THREE.Mesh;
  private power = { value: 0 };

  constructor() {
    this.mesh = new THREE.Mesh(
      new THREE.PlaneGeometry(2, 2),
      new THREE.ShaderMaterial({
        uniforms: { power: this.power },
        vertexShader: /* glsl */ `
          varying vec2 at;
          void main() {
            at = position.xy;
            gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
          }`,
        fragmentShader: /* glsl */ `
          uniform float power;
          varying vec2 at;
          void main() {
            float fade = 1.0 - smoothstep(0.0, 1.0, length(at));
            // Noise hides the bands of a slow fade.
            float noise = fract(sin(dot(gl_FragCoord.xy, vec2(12.9898, 78.233))) * 43758.5) / 255.0;
            gl_FragColor = vec4(0.03, 0.035, 0.05, 1.0) * clamp(fade * power + noise * step(0.01, power), 0.0, 1.0);
          }`,
        transparent: true,
        depthTest: false,
        depthWrite: false,
        blending: THREE.CustomBlending,
        blendSrc: THREE.OneFactor,
        blendDst: THREE.OneMinusSrcAlphaFactor,
      }),
    );
    this.mesh.renderOrder = -1;
    this.mesh.visible = false;
  }

  set(x: number, y: number, radius: number, power: number) {
    this.mesh.position.set(x, y, 0);
    this.mesh.scale.setScalar(radius);
    this.power.value = power;
    this.mesh.visible = power > 0.004;
  }

  dispose() {
    this.mesh.geometry.dispose();
    (this.mesh.material as THREE.Material).dispose();
  }
}

/** 0 to 1 and back to 0 during a spell, without a sudden change in brightness. */
export const dusk = (t: number, length = 2.5) =>
  THREE.MathUtils.smoothstep(t, 0, 0.3) *
  (1 - THREE.MathUtils.smoothstep(t, length - 1, length));

const dark = matchMedia("(prefers-color-scheme: dark)");
/** A dark page needs less shade. */
export const shadeNeeded = () => (dark.matches ? 0.35 : 0.82);
