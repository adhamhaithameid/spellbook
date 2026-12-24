/// Compiled when the app starts, so a build needs no separate Metal toolchain.
/// Light effects are premultiplied: their colour is never larger than their cover,
/// because the desktop shows through the window and would add up past white.
nonisolated let shaderSource = #"""
  #include <metal_stdlib>
  using namespace metal;

  struct Frame {
    float4x4 view;
    float4 eye;
    float4 sun;    // direction, strength
    float4 tint;   // colour of the sun, strength of the room
    float4 clock;  // seconds, pixels per point, projection scale
  };

  struct Piece {
    float4x4 model;
    float4 edge;     // colour, metal
    float4 back;     // colour, roughness of the face
    float4 foil;     // colour, iridescence
    float4 finish;   // light from the foil itself, clear coat, burn, has a face
  };

  // MARK: Noise

  static float hash(float2 p) { return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5); }
  static float noise(float2 p) {
    float2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + float2(1, 0)), f.x),
               mix(hash(i + float2(0, 1)), hash(i + float2(1, 1)), f.x), f.y);
  }

  // MARK: Cards

  struct CardVertex { float4 position; float4 normal; };  // position.w: 0 edge, 1 face, 2 back
  struct CardPoint {
    float4 position [[position]];
    float3 world;
    float3 normal;
    float2 card;
    float part [[flat]];
  };

  vertex CardPoint cardVertex(uint id [[vertex_id]], constant CardVertex *mesh [[buffer(0)]],
                              constant Frame &frame [[buffer(1)]], constant Piece &piece [[buffer(2)]]) {
    CardVertex v = mesh[id];
    CardPoint out;
    float4 world = piece.model * float4(v.position.xyz, 1);
    out.position = frame.view * world;
    out.world = world.xyz;
    out.normal = (piece.model * float4(v.normal.xyz, 0)).xyz;
    out.card = v.position.xy;
    out.part = v.position.w;
    return out;
  }

  static float panel(float3 d, float3 at, float size) {
    return smoothstep(1.0 - size, 1.0 - size * 0.5, dot(d, normalize(at)));
  }
  /// A photo studio around the card: a soft ceiling and three lamps.
  static float3 studio(float3 d, float rough) {
    float soft = 1.0 + rough * 1.5;
    float3 c = mix(float3(0.09, 0.09, 0.10), float3(0.5, 0.51, 0.53), smoothstep(-0.7, 0.9, d.y));
    c += 2.6 * panel(d, float3(-0.55, 0.62, 0.6), 0.16 * soft) / soft;
    c += 1.5 * panel(d, float3(0.85, 0.15, 0.55), 0.12 * soft) / soft;
    c += 1.0 * panel(d, float3(0.05, -0.55, 0.85), 0.08 * soft) / soft;
    return c;
  }
  static float3 screen(float3 c) {
    // A soft shoulder keeps bright paper from turning into a white patch.
    float peak = max(c.r, max(c.g, c.b));
    if (peak > 0.76) c *= (1.0 - 0.0576 / (peak - 0.52)) / peak;
    c = clamp(c, 0.0, 1.0);
    return select(1.055 * pow(c, 1.0 / 2.4) - 0.055, c * 12.92, c < 0.0031308);
  }

  fragment float4 cardFragment(CardPoint in [[stage_in]], constant Frame &frame [[buffer(1)]],
                               constant Piece &piece [[buffer(2)]], texture2d<float> face [[texture(0)]]) {
    constexpr sampler smooth(filter::linear, mip_filter::linear, max_anisotropy(8));
    float burn = piece.finish.z;
    float left = 1.0;
    if (burn > 0.0) {
      float line = (in.card.y + 1.05) / 2.1 * 0.7
        + 0.3 * (0.6 * noise(in.card * 5.0) + 0.4 * noise(in.card * 17.0));
      left = line - burn * 1.15;
      if (left < 0.0) discard_fragment();
    }

    float3 albedo = piece.edge.rgb;
    float metal = piece.edge.a, rough = 0.6, foil = 0.0;
    if (in.part > 1.5) { albedo = piece.back.rgb; metal = 0.0; rough = piece.back.a; }
    else if (in.part > 0.5 && piece.finish.w > 0.5) {
      float4 print = face.sample(smooth, float2(in.card.x / 1.5 + 0.5, 0.5 - in.card.y / 2.1));
      foil = smoothstep(0.35, 0.65, print.a);
      albedo = mix(print.rgb, piece.foil.rgb, foil);
      metal = foil;
      rough = mix(piece.back.a, 0.22, foil);
    }

    float3 n = normalize(in.normal), v = normalize(frame.eye.xyz - in.world), l = frame.sun.xyz;
    float nl = saturate(dot(n, l)), nv = saturate(dot(n, v)) + 1e-4;
    float3 h = normalize(l + v), sun = frame.tint.rgb * frame.sun.w;
    float a = rough * rough, a2 = a * a, nh = saturate(dot(n, h));
    float d = nh * nh * (a2 - 1.0) + 1.0;
    float3 f0 = mix(float3(0.04), albedo, metal);
    float3 fresnel = f0 + (1.0 - f0) * pow(1.0 - nv, 5.0);
    if (foil > 0.0 && piece.foil.a > 0.0) {
      // Thin film: the colour turns with the angle, as on real holographic foil.
      float path = 1.1 + 1.5 * nv + 0.55 * (in.card.x + in.card.y);
      float3 film = 0.5 + 0.5 * cos(6.2832 * path * float3(1.0, 1.21, 1.47));
      fresnel = mix(fresnel, fresnel * 0.35 + film * 0.95, foil * piece.foil.a);
    }
    float3 room = studio(reflect(-v, n), rough);
    float3 light = albedo * (1.0 - metal) * (sun * nl * 0.318 + frame.tint.a * 0.62);
    light += fresnel * (sun * nl * a2 / (3.1416 * d * d) * 0.16 + room * mix(0.4 * (1.0 - rough) * (1.0 - rough), 1.15, metal));
    // The clear coat is a thin sharp reflection over the print.
    float coat = in.part > 0.5 && in.part < 1.5 ? piece.finish.y : 0.0;
    light += coat * 0.6 * (0.04 + 0.96 * pow(1.0 - nv, 5.0)) * studio(reflect(-v, n), 0.1);
    light += piece.foil.rgb * piece.finish.x * foil;
    if (burn > 0.0) {
      light *= smoothstep(0.02, 0.16, left);
      light += float3(3.2, 0.85, 0.12) * smoothstep(0.05, 0.0, left);
    }
    return float4(screen(light), 1.0);
  }

  // MARK: Flat shapes with light on them

  struct Flat {
    float4x4 model;
    float4 box;     // half width, half height
    float4 color;
    float4 second;
    float4 state;   // time or turn, power, drawn, corners
  };
  struct FlatPoint { float4 position [[position]]; float2 at; };

  vertex FlatPoint flatVertex(uint id [[vertex_id]], constant Frame &frame [[buffer(1)]],
                              constant Flat &flat [[buffer(2)]]) {
    float2 corner = float2(id & 1 ? 1 : -1, id & 2 ? 1 : -1);
    FlatPoint out;
    out.at = corner * flat.box.xy;
    out.position = frame.view * flat.model * float4(out.at, 0, 1);
    return out;
  }

  /// Distance to the edge of a card. Negative inside.
  static float edgeOf(float2 p) {
    float2 q = abs(p) - float2(0.67, 0.97);
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.08;
  }
  static float4 lit(float3 c, float cover) {
    return float4(c, max(cover, max(c.r, max(c.g, c.b))));
  }

  fragment float4 shadowFragment(FlatPoint in [[stage_in]], constant Flat &flat [[buffer(2)]]) {
    float d = edgeOf(in.at);
    float soft = flat.state.x;
    float alpha = (1.0 - smoothstep(-soft * 0.6, soft, d)) * flat.state.y;
    return float4(0, 0, 0, alpha);
  }

  fragment float4 glowFragment(FlatPoint in [[stage_in]], constant Flat &flat [[buffer(2)]]) {
    float time = flat.state.x, power = flat.state.y;
    float d = edgeOf(in.at);
    if (d < -0.06) discard_fragment();
    d = max(d, 0.0);
    // Flames climb from the card. They are taller above it than below it.
    float rise = 0.7 + 0.5 * smoothstep(-1.0, 1.2, in.at.y);
    float flame = noise(float2(in.at.x * 5.0, in.at.y * 3.0 - time * 2.6));
    flame = 0.6 * flame + 0.4 * noise(float2(in.at.x * 11.0, in.at.y * 6.0 - time * 4.4));
    float reach = (0.06 + 0.3 * flame * flame * power) * rise;
    float light = exp(-d / reach) * (0.55 + 0.6 * flame);
    float rim = exp(-d * 46.0);
    float alpha = clamp(light + rim, 0.0, 1.0) * power;
    alpha = min(alpha * (1.0 - smoothstep(0.45, 0.62, d)), 1.0);
    float3 c = mix(mix(flat.second.rgb, flat.color.rgb, saturate(light * 1.3)), float3(1), rim * 0.75);
    return lit(c * alpha, alpha * 0.45);
  }

  fragment float4 sheenFragment(FlatPoint in [[stage_in]], constant Flat &flat [[buffer(2)]]) {
    float time = flat.state.x, power = flat.state.y;
    float d = edgeOf(in.at);
    if (d > -0.01) discard_fragment();
    // One band of light crosses the card, as on foil that turns in the hand.
    float along = in.at.x * 0.8 + in.at.y * 0.45;
    float band = exp(-pow((fract(time * 0.42) * 4.4 - 2.2 - along) * 3.4, 2.0));
    float stripes = 0.5 + 0.5 * sin(along * 26.0 + noise(in.at * 6.0) * 4.0);
    float3 c = mix(flat.color.rgb, flat.second.rgb, stripes);
    float inner = exp(d * 14.0) * (0.35 + 0.15 * sin(time * 3.0));
    float light = (band * (0.3 + 0.3 * stripes) + inner) * power;
    // The card below is solid, so this only adds.
    return float4(mix(c, float3(1), band * 0.5) * light, 0.0);
  }

  /// The focus ring: a band around the card, `state.x` away from it and `state.y` wide.
  fragment float4 focusFragment(FlatPoint in [[stage_in]], constant Flat &flat [[buffer(2)]]) {
    float d = edgeOf(in.at) - flat.state.x - flat.state.y * 0.5;
    float aa = fwidth(d);
    float alpha = 1.0 - smoothstep(flat.state.y * 0.5 - aa, flat.state.y * 0.5 + aa, abs(d));
    return float4(flat.color.rgb, 1.0) * alpha;
  }

  /// Fireworks need a dark sky, and the app behind the overlay can be white.
  fragment float4 shadeFragment(FlatPoint in [[stage_in]], constant Flat &flat [[buffer(2)]]) {
    float power = flat.state.y;
    float fade = 1.0 - smoothstep(0.0, 1.0, length(in.at));
    float grain = (hash(in.position.xy) - 0.5) / 128.0;  // hides the bands of a slow fade
    return float4(0.03, 0.035, 0.05, 1.0) * saturate(fade * power + grain * step(0.01, fade * power));
  }

  static float stroke(float d, float w) {
    float aa = fwidth(d);
    return (1.0 - smoothstep(w, w + aa, abs(d))) + 0.35 * exp(-abs(d) * 38.0);
  }
  /// Distance to the edge of a regular shape with n corners.
  static float polygon(float2 p, float n, float r, float spin) {
    float a = atan2(p.x, p.y) + spin, s = 6.2831853 / n;
    return cos(floor(0.5 + a / s) * s - a) * length(p) - r;
  }

  fragment float4 ringFragment(FlatPoint in [[stage_in]], constant Flat &flat [[buffer(2)]]) {
    float turn = flat.state.x, power = flat.state.y, drawn = flat.state.z, corners = flat.state.w;
    const float tau = 6.2831853;
    float r = length(in.at);
    float a = atan2(in.at.y, in.at.x);
    float light = stroke(r - 0.9, 0.006) + stroke(r - 0.74, 0.004);
    // Marks between the two outer circles.
    float place = (a + turn) / tau * 48.0;
    float cell = fract(place), index = floor(place);
    float size = index - 4.0 * floor(index / 4.0) < 0.5 ? 0.055 : 0.025;
    light += step(abs(cell - 0.5), 0.1) * step(abs(r - 0.82), size);
    if (corners > 0.5) {
      float n = corners > 8.0 ? 4.0 : corners;
      float inner = 0.74 * cos(3.14159 / n);
      float copies = corners > 8.0 || corners < 3.5 ? 3.0 : 2.0;
      for (float i = 0.0; i < copies; i++)
        light += stroke(polygon(in.at, n, inner, -turn * 0.7 + i * tau / n / copies), 0.004);
      light += stroke(r - inner * 0.62, 0.004);
    }
    if (r > 1.0) discard_fragment();
    float angle = fract(a / tau + 0.25);
    float written = smoothstep(0.0, 0.04, drawn * 1.04 - angle);
    // The point that writes the circle is the brightest.
    float tip = drawn < 1.0 ? exp(-abs(drawn - angle) * 40.0) : 0.0;
    float glow = exp(-abs(r - 0.82) * 9.0) * 0.16;
    float alpha = saturate((light + glow) * written + light * tip) * power;
    float3 c = mix(flat.color.rgb, float3(1), clamp(light * 0.35 + tip, 0.0, 0.8));
    return lit(c * alpha, alpha * 0.55);
  }

  // MARK: Particles

  struct Spark {
    float4 place;  // position, birth
    float4 speed;  // speed, life
    float4 tint;   // colour, size
    float4 kind;   // look, drag, gravity
  };
  struct SparkPoint {
    float4 position [[position]];
    float2 p;
    float3 tint;
    float3 spin;
    float age [[flat]];
    float look [[flat]];
  };

  vertex SparkPoint sparkVertex(uint corner [[vertex_id]], uint id [[instance_id]],
                                constant Spark *sparks [[buffer(0)]], constant Frame &frame [[buffer(1)]]) {
    Spark s = sparks[id];
    SparkPoint out;
    float t = frame.clock.x - s.place.w, age = t / max(s.speed.w, 1e-4), look = s.kind.x;
    out.age = age; out.look = look; out.tint = s.tint.rgb; out.p = 0; out.spin = 0;
    if (t < 0.0 || age >= 1.0) { out.position = float4(2, 2, 2, 1); return out; }
    // The path is a formula, so the CPU does no work for a particle in flight.
    float drag = s.kind.y;
    float slow = drag > 0.001 ? (1.0 - exp(-drag * t)) / drag : t;
    float3 at = s.place.xyz + s.speed.xyz * slow;
    at.y -= s.kind.z * (drag > 0.001 ? (t - slow) / drag : 0.5 * t * t);
    float seed = fract(sin(dot(s.place.xy + s.speed.xy, float2(12.9898, 78.233))) * 43758.5);
    if (look > 0.5 && look < 2.5) {
      at.x += sin(t * (3.0 + seed * 4.0) + seed * 6.28) * 7.0 * min(t, 1.0);
      at.z += cos(t * (2.0 + seed * 3.0) + seed * 6.28) * 7.0 * min(t, 1.0);
    }
    float spin = seed * 6.28 + t * (seed - 0.5) * 14.0;
    out.spin = look > 4.5 ? float3(s.tint.w)
      : float3(cos(spin), sin(spin), abs(cos(t * (4.0 + seed * 7.0) + seed * 6.28)));
    float shrink = look > 3.5 ? 1.0 : look > 1.5 && look < 2.5 ? 1.0 - smoothstep(0.8, 1.0, age) : 1.0 - age * age;
    out.p = float2(corner & 1 ? 1 : -1, corner & 2 ? 1 : -1);
    at.xy += out.p * s.tint.w * shrink * 0.5;
    out.position = frame.view * float4(at, 1);
    return out;
  }

  fragment float4 sparkFragment(SparkPoint in [[stage_in]]) {
    float2 p = in.p;
    float d = length(p), age = in.age, alpha, add = 0.55;  // light adds, paper covers
    float3 color = in.tint;
    if (in.look < 1.5) {
      float core = exp(-d * d * 14.0);
      float halo = exp(-d * d * 3.5) * 0.4 * (1.0 - smoothstep(0.8, 1.0, d));
      color = mix(in.tint, float3(1), core * (1.0 - age) * 0.85);
      if (in.look > 0.5) color *= mix(float3(1), float3(0.9, 0.35, 0.15), age);
      alpha = saturate(core + halo) * (1.0 - age * age);
    } else if (in.look < 2.5) {
      float2 q = float2(p.x * in.spin.x - p.y * in.spin.y, p.x * in.spin.y + p.y * in.spin.x);
      q.y /= max(in.spin.z, 0.08);
      if (abs(q.x) > 0.6 || abs(q.y) > 0.42) discard_fragment();
      color *= 0.72 + 0.28 * in.spin.z;
      alpha = 1.0;
      add = 0.0;
    } else if (in.look > 4.5) {
      // A word of a text: a bar with round ends.
      float2 q = abs(p) * in.spin.x * 0.5;
      float bar = length(float2(max(q.x - (in.spin.x * 0.5 - 2.6), 0.0), q.y));
      alpha = (1.0 - smoothstep(1.7, 2.6, bar)) * (1.0 - age * age);
      color = mix(float3(1), in.tint, smoothstep(0.0, 0.5, age));
      add = 0.1;
    } else if (in.look < 3.5) {
      float star = exp(-abs(p.x) * 16.0) * (1.0 - abs(p.y)) + exp(-abs(p.y) * 16.0) * (1.0 - abs(p.x));
      star = (star + exp(-d * d * 26.0)) * (1.0 - smoothstep(0.7, 1.0, d));
      color = mix(in.tint, float3(1), saturate(star) * 0.6);
      alpha = saturate(star) * sin(age * 3.1416);
    } else {
      alpha = exp(-d * d * 4.0) * (1.0 - smoothstep(0.75, 1.0, d)) * pow(1.0 - age, 2.0) * 0.5;
    }
    return lit(color * alpha, alpha * (1.0 - add));
  }
  """#
