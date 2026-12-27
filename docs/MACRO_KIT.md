# Macro architecture kit — racing-scale blockout v1

The macro kit extends the existing [Scrapyard kit](SCRAPYARD_KIT.md) rather
than replacing it. Small objects read as details at 300–400 km/h; the
major shapes that guide racing should occupy tens or hundreds of metres.
These original simple structures use the same material resources and
standard Godot nodes. No third-party asset pack was imported.

## Open and build

- Open `kits/macro/gallery.tscn` in the editor to see all ten pieces together.
  This is a static scene gallery, not a race layout.
- Drag individual `.tscn` files from `kits/macro/` into any ordinary world
  scene. Leave the root instance intact for easy reuse, or Make Local on a
  copy if you want to alter the structure. Ordinary architecture pieces have meshes and collision; the grind rail is a visual path guide with no beam collider.
- `worlds/macro_works.tscn` is a compact, editable 2 km playground showing the
  macro-first workflow. Its world is independent of `layouts/macro_works.tscn`.
  F6 on the layout launches solo. Session → Course → **Macro Works — kit
  playground** launches the race; current Predictive pack support is
  experimental and follows the central guide, not the elevated alternative.
- Source shapes are authored in metres, compatible with 4 m snap increments
  for the main layout. Origins are at center, ground level (Y=0). The
  long axis and forward direction are usually -Z; Retaining Wall extends
  in X. Prefer modular connection to nonuniform scaling. Use terrain
  flatten stamps to make foundations when building on uneven landscape.

## Catalog

| Scene | Nominal footprint | Racing affordance |
|---|---:|---|
| warehouse_shell | 120 × 80 m | Open gables, broad central passage, side bays, pitched roof |
| industrial_skeleton | 160 × 100 m | Alternating columns, two elevated wings, open ground passage |
| elevated_deck | 48 × 152 m | 16 m high running surface, drive beneath it between supports |
| portal_bridge | 44 × 200 m | 40 m wide deck with side trusses, +16 m driving surface |
| long_ramp | 48 × 120 m | Ground to +16 m; continuous shallow grade (about 7.6 degrees) |
| loading_platform | 100 × 144 m including ramp | +8 m deck, 40 m approach ramp, open lower level |
| retaining_wall | 100 × 12 m | Long boundary / occlusion mass; repeat or rotate |
| dry_dock | 104 × 248 m | Open lower passage and elevated quays, gatehouse silhouettes |
| container_yard | 92 × 164 m | Coherent groups of existing containers; central open lane |
| rock_outcrop | approx. 100 × 55 m | Broad angular landmark / solid line obstruction |
| grind_rail | 100 m default, editable Curve3D | Orange/steel beam with authored grinding constraint; see [authoring guide](GRINDING_LAB.md) |

Footprints are nominal, not precise mesh bounding boxes. Some fascia,
sloped roofs and faceted outcrops extend past those dimensions; inspect the
geometry before snapping tightly against another piece.

## Connections and collision

Main deck surface Y = 16 m. Attach Long Ramp center 60 m before deck's
near edge; its high end is local Z = -60. An Elevated Deck's ends are
local Z = ±76; Portal Bridge ends at ±100. Position the next center so
these ends coincide. Rotate the ramp 180 degrees for a descent (high end
on positive Z then). Loading Platform is a separate 8 m height system and
has its own front ramp. Connect compatible heights rather than scaling
collision shapes. Dry Dock does not cut a hole into existing terrain:
place it at the lower basin level, use terrain stamps around it to form
higher banks if desired.

Example (same X, all origins Y=0):
- Long Ramp z = -1040
- Elevated Deck z = -1176
- Portal Bridge z = -1352
- reversed Long Ramp z = -1512

Drivable decks and ramps are separate StaticBody3D on layer value 5
(world + traversable ground bit 4). Walls, supports and overhead trusses
are separate bodies on world layer 1. Avoid combining them into a solid
whole-building AABB. Decorative edge paint uses no collision. The AI
Phase 1 cache samples the highest available ground in a horizontal cell,
so it still cannot choose between stacked routes. Human physics can use
both; design the initial AI guide to stay on a single coherent surface.
See [freeform phase 1](FREEFORM_PHASE1.md).

## Source and iteration

`python tools/build_macro_kit.py` generates the stock native Godot scenes
and the original faceted rock OBJ. Use `--force` only to regenerate stock
files; the tool never changes world/layout scenes. Duplicated or locally
edited pieces should have separate filenames. StaticBox/Convex bodies are
matched to the visual geometry; small decorative things remain the
existing kit's role. This is a gameplay blockout kit, not production art.
No full-level mesh merge, LOD generation, or automatic scenery scattering
is included. Profile larger fields and repeated architecture on the
owner's laptop before treating the kit as production-ready.

## Validation

```sh
godot --headless --fixed-fps 60 --path . -- --course=freeform_macro_works --shared-tuning --test=res://tests/macro_kit_probe.gd
```

Checks scene loading/catalog, ground and semantic layer on all main
passages, matched 16 m ramp/deck/bridge joins, lower bridge clearance,
real container and dry dock collisions, real driving up the ramp and
back down, and an actual solo run through the complete central route.
These are traversability checks, not a human gameplay or AI branch
selection validation.
