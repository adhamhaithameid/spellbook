import { Aura } from "./aura";
import { CardModel } from "./card";
import type { CardData } from "./icons";
import { dusk, shadeNeeded } from "./shade";
import { Sound } from "./sound";
import { castSpell, toText, trail } from "./spells";
import { type CardStyle, STYLES, type StyleId, styleOf, W } from "./styles";
import { Spring, World } from "./world";

export interface Spell {
  style: StyleId;
  cards: CardData[];
  reduced: boolean;
  sound: boolean;
  /** Card width in pixels. */
  width: number;
}

/** The spell outside the panel: a trail while a card moves, fireworks where it lands. */
export class Overlay {
  /** Runs when the last light is gone. */
  onEnd = () => {};
  private world: World;
  private aura = new Aura();
  private sound = new Sound();
  private style: CardStyle = STYLES[0] as CardStyle;
  private spell?: Spell;
  private models: CardModel[] = [];
  private state: "idle" | "drag" | "drop" = "idle";
  private at = { x: 0, y: 0 };
  private seen?: { x: number; y: number; time: number };
  private time = 0;
  private size = new Spring();
  private tilt = new Spring();
  private power = new Spring();
  private rest = 0;

  constructor(canvas: HTMLCanvasElement) {
    this.world = new World(canvas, false);
    this.world.scene.add(this.aura.glow);
    this.world.step = this.step;
  }

  /** For a bug report. */
  get health() {
    return this.world.health;
  }

  set onSlow(report: (message: string) => void) {
    this.world.onSlow = report;
  }

  /** Loads the shaders, so that the first spell does not wait. */
  warmUp() {
    const face = { id: "", kind: "prompt", title: "", text: "" } as const;
    const model = new CardModel(this.style, face, 0.1);
    this.world.scene.add(model.group);
    this.world.photo(16, 16, [model.group]);
    model.dispose();
  }

  /** A drag starts. The cards are made now, so that the drop does not wait. */
  begin(spell: Spell) {
    this.clear();
    this.spell = {
      ...spell,
      reduced: spell.reduced || this.world.still,
    };
    this.sound.on = spell.sound;
    this.sound.lift();
    this.style = styleOf(spell.style);
    this.world.light(this.style);
    this.aura.wear(this.style);
    this.state = "drag";
    this.world.shown = true;
    this.time = 0;
    this.seen = undefined;
    this.size.jump(spell.width * 1.1);
    this.tilt.jump(-1.1);
    this.power.jump(0);
    if (this.spell.reduced) return;
    this.models = spell.cards.slice(0, 3).map((data, i) => {
      const model = new CardModel(this.style, data, 0.55);
      model.group.scale.setScalar(spell.width / W);
      model.group.rotation.set(-0.1, 0.16, -0.05 - i * 0.035);
      model.group.visible = false;
      this.world.scene.add(model.group);
      return model;
    });
  }

  move(x: number, y: number) {
    if (this.state !== "drag") return;
    const [px, py] = this.world.at(x, y);
    const now = performance.now();
    const { seen, spell } = this;
    if (seen && spell && !spell.reduced) {
      const dt = Math.max(now - seen.time, 8) / 1000;
      const [vx, vy] = [(px - seen.x) / dt, (py - seen.y) / dt];
      if (Math.hypot(vx, vy) > 40)
        trail(this.world.fx, this.style, px, py, vx, vy);
    }
    this.seen = { x: px, y: py, time: now };
    this.at = { x: px, y: py };
    this.world.wake();
  }

  /** The card is accepted at this place. */
  drop(x: number, y: number) {
    const { spell } = this;
    if (!spell || this.state === "drop") return;
    const [px, py] = this.world.at(x, y);
    this.at = { x: px, y: py };
    this.state = "drop";
    this.time = 0;
    this.sound.cast(this.style);
    if (!spell.reduced) {
      this.models.forEach((model, i) => {
        model.group.position.set(px + i * 7, py + i * 6, -i * 6);
      });
      const spot = {
        x: px,
        y: py,
        top: this.world.height / 2,
        width: spell.width,
      };
      // The app has the text now, so the card becomes text at once.
      toText(this.world.fx, this.style, spot);
      castSpell(this.world.fx, this.style, spot, 0.04);
    }
    this.world.wake();
  }

  /** Nothing accepted the card. The light goes out. */
  cancel() {
    this.world.fx.clear();
    this.finish();
  }

  dispose() {
    this.clear();
    this.aura.dispose();
    this.world.dispose();
  }

  private clear() {
    for (const model of this.models) model.dispose();
    this.aura.sheen.removeFromParent();
    this.aura.set(0, 0);
    this.models = [];
    this.spell = undefined;
    this.state = "idle";
    this.world.shade.set(0, 0, 1, 0);
    this.world.ring.set({ drawn: 0, power: 0, turn: 0, size: 1 });
  }

  private step = (dt: number): boolean => {
    const { spell, world, state } = this;
    if (!spell) return false;
    this.time += dt;
    const t = this.time;
    const { mesh } = world.ring;

    if (spell.reduced) {
      // No movement: a circle that comes and goes at the place of the drop.
      if (state !== "drop") return false;
      mesh.position.set(this.at.x, this.at.y, 0);
      mesh.rotation.x = 0;
      const power = Math.sin(Math.min(t / 0.7, 1) * Math.PI) * 0.9;
      world.ring.set({ drawn: 1, power, turn: 0, size: spell.width * 1.5 });
      if (t < 0.7) return true;
      this.finish();
      return false;
    }

    const dropped = state === "drop";
    this.size.goal = spell.width * (dropped ? 2.9 : 1.75);
    this.tilt.goal = dropped ? 0 : -1.1;
    this.power.goal = dropped ? (t < 0.75 ? 1 : 0) : 0.75;
    this.size.step(dt, 120, 15);
    this.tilt.step(dt, 90, 15);
    this.power.step(dt, 60, 15);
    mesh.position.set(
      this.at.x,
      this.at.y - (dropped ? 0 : spell.width * 0.72),
      0,
    );
    mesh.rotation.x = this.tilt.value;
    this.rest += dt * (dropped ? 2.4 : 0.9);
    world.ring.set({
      drawn: dropped ? 1 : Math.min(t / 0.7, 1),
      power: Math.max(this.power.value, 0),
      turn: this.rest,
      size: this.size.value,
    });

    world.shade.set(
      this.at.x,
      this.at.y + (dropped ? 120 : -60),
      dropped ? 640 : 260,
      shadeNeeded() *
        (dropped
          ? Math.max(dusk(t), 0.4 * Math.max(1 - t * 3, 0))
          : Math.min(t / 0.7, 1) * 0.4),
    );

    // The system draws the card above this window. The energy shows around it.
    const card = this.models[0]?.group;
    if (card) {
      card.position.set(this.at.x, this.at.y, 0);
      this.aura.follow(card, this.style.depth);
    }
    this.aura.set(
      dropped
        ? Math.max(1.6 - t * 5, 0)
        : Math.min(t / 0.25, 1) * (1 + 0.12 * Math.sin(this.rest * 9)),
      this.rest * 1.6,
    );
    if (!dropped) return true;
    for (const model of this.models) model.group.visible = t < 0.07;
    if (t < 2.5 || world.fx.busy) return true;
    this.finish();
    return false;
  };

  private finish() {
    this.clear();
    // One empty frame, so that the next spell does not start with an old picture.
    this.world.wake();
    this.world.shown = false;
    this.onEnd();
  }
}
