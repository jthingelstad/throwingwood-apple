/// The GPU's side of `MetalCanvas`. Kept as text and compiled when the app first draws, so the
/// package builds the same from Xcode and from `swift test` (the system keeps the compiled
/// form for the next launch).
enum MetalShaders {
  static let source = """
    #include <metal_stdlib>
    using namespace metal;

    // CanvasVertex: 32 bytes
    struct TWVertex {
      packed_float2 at;
      packed_ushort4 color;
      packed_float4 t;
    };
    struct TWCorner {
      float4 position [[position]];
      half4 color;
      float4 t;
    };
    struct TWPass { float2 origin; float2 size; };

    vertex TWCorner tw_vertex(uint id [[vertex_id]], const device TWVertex *v [[buffer(0)]],
                              constant TWPass &pass [[buffer(1)]]) {
      TWVertex c = v[id];
      float2 p = (float2(c.at) - pass.origin) / pass.size * 2 - 1;
      TWCorner out;
      out.position = float4(p.x, -p.y, 0, 1);
      out.color = half4(float4(ushort4(c.color)) / 65535);
      out.t = float4(c.t);
      return out;
    }

    // how much of the pixel a line covers: 1 inside it, fading over the pixel at its edge,
    // and never more than the line is wide
    static inline float covered(float4 t) {
      if (t.z < 0) return 1;
      return clamp(min(t.z + 0.5 - length(t.xy), 2 * t.z), 0.0, 1.0);
    }
    fragment half4 tw_shape(TWCorner in [[stage_in]]) { return in.color * half(covered(in.t)); }
    fragment half4 tw_once(TWCorner in [[stage_in]]) {
      float k = covered(in.t);
      if (k <= 0.02) discard_fragment();
      return in.color * half(k);
    }
    fragment void tw_stencil(TWCorner in [[stage_in]]) {}

    fragment half4 tw_image(TWCorner in [[stage_in]], texture2d<half> image [[texture(0)]]) {
      constexpr sampler s(filter::linear, mip_filter::linear, address::clamp_to_edge);
      return image.sample(s, in.t.xy) * in.color.a;
    }
    fragment half4 tw_dots(TWCorner in [[stage_in]], texture2d<half> image [[texture(0)]]) {
      constexpr sampler s(filter::nearest, address::repeat);
      return image.sample(s, in.t.xy) * in.color.a;
    }
    fragment half4 tw_layer(TWCorner in [[stage_in]], texture2d<half> image [[texture(0)]]) {
      return image.read(uint2(max(in.t.xy, 0.0))) * in.color.a;
    }

    // stops: (count, before, after, alpha), (from, to), (radii, radial), colours, places
    fragment half4 tw_gradient(TWCorner in [[stage_in]], const device float4 *g [[buffer(0)]]) {
      int n = int(g[0].x);
      float2 p = in.t.xy, a = g[1].xy, b = g[1].zw;
      float at = 0;
      if (g[2].z > 0) {
        // the largest circle through p, of all those between the two
        float r0 = g[2].x, dr = g[2].y - g[2].x;
        float2 d = b - a, q = p - a;
        float A = dot(d, d) - dr * dr, B = dot(q, d) + r0 * dr, C = dot(q, q) - r0 * r0;
        if (abs(A) < 1e-6) {
          if (abs(B) < 1e-9) discard_fragment();
          at = C / (2 * B);
        } else {
          float D = B * B - A * C;
          if (D < 0) discard_fragment();
          D = sqrt(D);
          float hi = max((B + D) / A, (B - D) / A), lo = min((B + D) / A, (B - D) / A);
          bool ok = r0 + hi * dr >= 0 && (hi <= 1 || g[0].z > 0);
          at = ok ? hi : lo;
          if (r0 + at * dr < 0) discard_fragment();
        }
      } else {
        float2 d = b - a;
        at = dot(p - a, d) / max(dot(d, d), 1e-9);
      }
      if ((at < 0 && g[0].y == 0) || (at > 1 && g[0].z == 0)) discard_fragment();
      const device float4 *color = g + 3, *place = g + 3 + n;
      float4 c = color[n - 1];
      if (at <= place[0].x) c = color[0];
      else for (int i = 1; i < n; i++) if (at <= place[i].x) {
        c = mix(color[i - 1], color[i], (at - place[i - 1].x) / max(place[i].x - place[i - 1].x, 1e-6));
        break;
      }
      c.a *= g[0].w;
      return half4(float4(c.rgb * c.a, c.a));
    }
    """
}
