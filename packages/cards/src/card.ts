import * as THREE from "three";
import type { CardData } from "./icons";
import {
  type CardStyle,
  faceGeometry,
  H,
  outline,
  TEAR_Y,
  texture,
  W,
} from "./styles";

const smooth = THREE.MathUtils.smoothstep;

type Part = { body: THREE.BufferGeometry; face: THREE.BufferGeometry };
const parts = new Map<string, Part>();

function part(style: CardStyle, top: number, bottom: number): Part {
  const key = `${style.id} ${top} ${bottom}`;
  let found = parts.get(key);
  if (!found) {
    const shape = outline(style.outline, top, bottom);
    const bevel = Math.min(style.depth * 0.3, 0.012);
    found = {
      body: new THREE.ExtrudeGeometry(shape, {
        depth: style.depth - bevel * 2,
        bevelSize: bevel,
        bevelThickness: bevel,
        bevelOffset: -bevel,
        bevelSegments: 2,
        curveSegments: 10,
      }).translate(0, 0, bevel),
      face: faceGeometry(shape),
    };
    parts.set(key, found);
  }
  return found;
}

/** One 3D card. Move `group`. The cast animation moves only the card inside it. */
export class CardModel {
  readonly group = new THREE.Group();
  private card = new THREE.Group();
  private stub?: THREE.Object3D;
  private hole?: THREE.Object3D;
  private burn = { value: 0 };
  private own: { dispose(): void }[] = [];

  constructor(
    readonly style: CardStyle,
    readonly data: CardData,
    detail: number,
  ) {
    this.group.add(this.card);
    this.build(detail);
  }

  private keep<T extends { dispose(): void }>(thing: T): T {
    this.own.push(thing);
    return thing;
  }

  private build(detail: number) {
    const { style: s, data } = this;
    const map = this.keep(
      texture((c, w, h) => s.draw(c, data, w, h), {
        color: true,
        detail,
        grain: s.grain,
      }),
    );
    const face = this.keep(new THREE.MeshPhysicalMaterial({ ...s.face, map }));
    const edge = this.keep(new THREE.MeshPhysicalMaterial(s.edge));
    const back = this.keep(
      new THREE.MeshPhysicalMaterial({ ...s.face, color: s.back }),
    );
    if (s.cast === "embers")
      for (const m of [face, edge, back]) dissolve(m, this.burn);
    const foil =
      s.foil &&
      this.keep(
        new THREE.MeshPhysicalMaterial({
          ...s.foil.material,
          envMapIntensity: 2.4,
          alphaMap: this.keep(
            texture(
              (c, w, h) => {
                c.fillStyle = "#000";
                c.fillRect(0, 0, w, h);
                s.foil?.draw(c, data, w, h);
              },
              { color: false, detail },
            ),
          ),
          alphaTest: 0.5,
          polygonOffset: true,
          polygonOffsetFactor: -2,
        }),
      );

    const piece = (top: number, bottom: number) => {
      const { body, face: flat } = part(s, top, bottom);
      const group = new THREE.Group();
      const solid = new THREE.Mesh(body, edge);
      solid.castShadow = solid.receiveShadow = true;
      const front = new THREE.Mesh(flat, face);
      front.position.z = s.depth + 0.001;
      front.receiveShadow = true;
      const rear = new THREE.Mesh(flat, back);
      rear.rotation.y = Math.PI;
      rear.position.z = -0.001;
      group.add(solid, front, rear);
      if (foil) {
        const shine = new THREE.Mesh(flat, foil);
        shine.position.z = s.depth + 0.002;
        group.add(shine);
      }
      return group;
    };

    if (s.outline === "ticket") {
      this.stub = piece(TEAR_Y, -H / 2);
      this.card.add(piece(H / 2, TEAR_Y), this.stub);
    } else this.card.add(piece(H / 2, -H / 2));

    if (data.kind === "combo") {
      // A combo is a small pile, so it reads as more than one card.
      const { body } = part(s, H / 2, -H / 2);
      for (const i of [1, 2]) {
        const under = new THREE.Mesh(body, edge);
        under.position.set(i * 0.05, i * 0.045, -i * (s.depth + 0.006));
        under.rotation.z = -i * 0.018;
        under.castShadow = under.receiveShadow = true;
        this.card.add(under);
      }
      if (s.join !== "none")
        this.card.add(s.join === "clip" ? this.clip() : this.ribbon());
    }
    if (s.extra === "wax") this.card.add(this.wax());
    if (s.cast === "punch") {
      this.hole = new THREE.Mesh(
        this.keep(new THREE.CircleGeometry(0.075, 32)),
        this.keep(new THREE.MeshBasicMaterial({ color: "#3a332b" })),
      );
      this.hole.position.set(W / 2 - 0.16, -H / 2 + 0.16, s.depth + 0.003);
      this.hole.visible = false;
      this.card.add(this.hole);
    }
  }

  /** Shows the cast at `t` seconds. Returns true when the card is gone. */
  cast(t: number): boolean {
    const g = this.card;
    switch (this.style.cast) {
      case "embers":
        this.burn.value = smooth(t, 0, 0.9);
        return t > 0.9;
      case "sweep": {
        const go = smooth(t, 0.12, 0.55);
        g.rotation.y = smooth(t, 0, 0.55) * Math.PI * 2.5;
        g.position.y = go * 0.6;
        g.scale.setScalar(Math.max(1 - go, 0.001));
        return t > 0.55;
      }
      case "flip": {
        const turn = smooth(t, 0, 0.6);
        g.rotation.y = turn * Math.PI * 3;
        g.position.z = Math.sin(turn * Math.PI) * 0.8;
        g.scale.setScalar(Math.max(1 - smooth(t, 0.5, 0.75), 0.001));
        return t > 0.75;
      }
      case "punch":
        g.position.z = -Math.sin(smooth(t, 0, 0.18) * Math.PI) * 0.5;
        if (t > 0.09 && this.hole) this.hole.visible = true;
        g.rotation.x = smooth(t, 0.22, 0.6) * -1.2;
        g.scale.setScalar(Math.max(1 - smooth(t, 0.3, 0.6), 0.001));
        return t > 0.6;
      case "tear": {
        const open = smooth(t, 0, 0.18);
        const fall = Math.max(0, t - 0.16);
        if (this.stub) {
          // Turn around the right end of the tear line, as a hand tears paper.
          const a = open * -0.42 - fall * 1.6;
          const px = W / 2;
          this.stub.rotation.set(fall * 2.2, 0, a);
          this.stub.position.set(
            px - (px * Math.cos(a) - TEAR_Y * Math.sin(a)) + fall * 0.5,
            TEAR_Y -
              (px * Math.sin(a) + TEAR_Y * Math.cos(a)) -
              fall * fall * 9,
            open * 0.12 + fall * 0.4,
          );
        }
        const go = smooth(t, 0.3, 0.75);
        g.position.y = go * 0.5;
        g.rotation.y = go * 2.4;
        g.scale.setScalar(Math.max(1 - go, 0.001));
        return t > 0.75;
      }
    }
  }

  /** Puts the card back as it was before the cast. */
  mend() {
    this.burn.value = 0;
    this.card.position.set(0, 0, 0);
    this.card.rotation.set(0, 0, 0);
    this.card.scale.setScalar(1);
    this.stub?.position.set(0, 0, 0);
    this.stub?.rotation.set(0, 0, 0);
    if (this.hole) this.hole.visible = false;
  }

  dispose() {
    this.group.removeFromParent();
    for (const thing of this.own) thing.dispose();
  }

  private wax() {
    const geometry = this.keep(new THREE.SphereGeometry(0.17, 40, 24));
    const p = geometry.getAttribute("position");
    const turn = this.data.title.length;
    for (let i = 0; i < p.count; i++) {
      const a = Math.atan2(p.getY(i), p.getX(i));
      const wobble = 1 + 0.09 * Math.sin(a * 3 + turn) + 0.05 * Math.sin(a * 7);
      const r = Math.hypot(p.getX(i), p.getY(i));
      // A stamp leaves a flat centre with a raised rim.
      const z = p.getZ(i) * 0.3 * (r < 0.1 ? 0.62 : 1);
      p.setXYZ(i, p.getX(i) * wobble, p.getY(i) * wobble, z);
    }
    geometry.computeVertexNormals();
    const material = this.keep(
      new THREE.MeshPhysicalMaterial({
        color: "#8e1f16",
        roughness: 0.38,
        clearcoat: 0.5,
        clearcoatRoughness: 0.3,
      }),
    );
    dissolve(material, this.burn);
    const seal = new THREE.Mesh(geometry, material);
    seal.position.set(W / 2 - 0.26, -H / 2 + 0.26, this.style.depth);
    seal.castShadow = true;
    return seal;
  }

  private clip() {
    const group = new THREE.Group();
    const steel = this.keep(
      new THREE.MeshStandardMaterial({
        color: "#22211f",
        metalness: 0.6,
        roughness: 0.42,
      }),
    );
    const wire = this.keep(
      new THREE.MeshStandardMaterial({
        color: "#d5d3cd",
        metalness: 1,
        roughness: 0.25,
      }),
    );
    const side = new THREE.Shape();
    side.moveTo(0, -0.05);
    side.lineTo(0.17, 0.02);
    side.lineTo(0.17, 0.05);
    side.lineTo(0, 0.24);
    side.lineTo(-0.02, 0.24);
    side.closePath();
    const body = new THREE.Mesh(
      this.keep(
        new THREE.ExtrudeGeometry(side, { depth: 0.52, bevelEnabled: false }),
      ),
      steel,
    );
    body.rotation.set(0, Math.PI / 2, Math.PI / 2, "ZYX");
    body.position.set(0.26, H / 2 - 0.07, 0.05);
    body.castShadow = true;
    const points = [
      [-0.15, 0],
      [-0.1, -0.28],
      [-0.12, -0.42],
      [0, -0.5],
      [0.12, -0.42],
      [0.1, -0.28],
      [0.15, 0],
    ] as const;
    const curve = new THREE.CatmullRomCurve3(
      points.map(([x, y]) => new THREE.Vector3(x, y, 0)),
    );
    const loop = new THREE.Mesh(
      this.keep(new THREE.TubeGeometry(curve, 50, 0.014, 8)),
      wire,
    );
    // The handle folds up, so that the title below stays readable.
    loop.rotation.z = Math.PI;
    loop.position.set(0, H / 2 + 0.08, 0.14);
    loop.scale.setScalar(0.5);
    group.add(body, loop);
    group.scale.setScalar(0.55);
    group.position.y = (H / 2) * 0.45;
    return group;
  }

  private ribbon() {
    const { depth } = this.style;
    const band = new THREE.Mesh(
      this.keep(new THREE.BoxGeometry(W + 0.05, 0.13, depth * 3 + 0.07)),
      this.keep(
        new THREE.MeshPhysicalMaterial({
          color: "#7b1f1a",
          roughness: 0.55,
          sheen: 1,
          sheenColor: "#d6695c",
        }),
      ),
    );
    band.position.set(0, -0.35, -depth / 2);
    band.castShadow = true;
    return band;
  }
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
