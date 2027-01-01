shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// The same paint for walls, floors and columns with pieces missing. Looking up which piece a pixel belongs
// to costs 2 to 3 ms a frame when everything on screen does it, so only what is broken uses this one.
#define HOLES
#include "surface.gdshaderinc"
