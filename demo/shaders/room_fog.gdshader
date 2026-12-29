shader_type spatial;
// Fog in an axis-aligned box: one ray/box test and one depth read, no marching.
render_mode unshaded, cull_front, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 box_min; uniform vec3 box_max;
// Walls-down cut plane, as in the building shader.
uniform float cut_y = 1000000.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform float density = 0.2;
uniform float height = 1.5; // fall-off above the floor
varying vec3 wp;
void vertex(){ wp = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }
void fragment(){
  float d = texture(depth_tex, SCREEN_UV).r;
  vec3 ndc = vec3(SCREEN_UV*2.0-1.0, d);
  if (OUTPUT_IS_SRGB) ndc.z = d*2.0-1.0;
  vec4 v = INV_PROJECTION_MATRIX*vec4(ndc,1.0); v.xyz/=v.w;
  vec3 hit = (INV_VIEW_MATRIX*vec4(v.xyz,1.0)).xyz;
  vec3 ro = CAMERA_POSITION_WORLD; vec3 rd = hit-ro; float len = length(rd); rd/=len;
  vec3 top=vec3(box_max.x,min(box_max.y,cut_y),box_max.z);
  vec3 a=(box_min-ro)/rd, b=(top-ro)/rd; vec3 lo=min(a,b), hi=max(a,b);
  float t0=max(max(max(lo.x,lo.y),lo.z),0.0), t1=min(min(min(hi.x,hi.y),hi.z),len);
  if (t1<=t0) discard;
  // integral of exp(-(y-floor)/height) along the segment
  float y0=ro.y+rd.y*t0-box_min.y, y1=ro.y+rd.y*t1-box_min.y, dy=y1-y0;
  float m = abs(dy)<0.001 ? exp(-y0/height) : height*(exp(-y0/height)-exp(-y1/height))/dy;
  ALBEDO=tint.rgb; ALPHA=1.0-exp(-density*m*(t1-t0));
}
