# `modular_dmrun/` — DMRun Pixel Runtime Architecture / DMRun 像素物理运行时架构

Top-level modular layer isolating **DMRun pixel-resolution movement, collision geometry, and floor-hazard detection** from upstream TGStation / TianGuan13 `code/`.  
顶层模块化目录，将 **DMRun 像素级移动、碰撞几何与地面触发检测** 与上游 TGStation / TianGuan13 `code/` 解耦，确保上游合并接近零冲突，并让未来新增的物品、载具、陷阱与 Boss 自动获得像素级支持。

---

## 4-Layer Architecture / 四层架构设计

1. **Layer 1 — Rust Native Engine (`dmrun` server / Rust 原生引擎层)**
   - Provides O(1) cached native pixel primitives probed lazily via `dmrun_pixel_movement_enabled("pixel_ops_version")` (`dmrun_has_native_pixel_ops()` v2, `v3`, `v4`):
     - `dmrun_native_icon_alpha_box` — tight non-transparent sprite alpha bounds.
     - `dmrun_native_atom_transform_box` — affine-transformed world-pixel AABB.
     - `dmrun_native_sprite_box_overlap` / `dmrun_native_sprite_ray_hit` — exact sprite-pixel overlap & raycast.
     - `dmrun_native_oversized_atoms` — spatial AABB lookup for oversized transforms / multi-tile sprites (`w > 32 || h >= 64`).
   - All native calls degrade transparently to pure-DM fallbacks when running on older binaries or pure DM.

2. **Layer 2 — Pixel Geometry Core (`modular_dmrun/code/pixel_geometry.dm` / 像素几何核心层)**
   - **Coordinate & Distance Primitives**: `dmrun_pixel_x/y/dx/dy`, `dmrun_pixel_dist`, `dmrun_pixel_dir`, `dmrun_pixel_angle`, `dmrun_in_pixel_reach`, `dmrun_pixel_ray_clear`, `dmrun_find_arc_targets`.
   - **2.5D Hitboxes & Deterministic Bounds**: `dmrun_nav_box`, `dmrun_living_nav_box` (2.5D standing/lying/scaled human boxes), `dmrun_visual_box`, `dmrun_foot_box`, `dmrun_composite_nav_box`.
     - Explicit rules govern turfs, humans, full-tile barriers (doors/windows/grilles/vending/forcefields), tables, closets/crates, compact ridden vehicles, and iconic oversized entities (`speedwagon`, `energy_ball`), with deterministic defaults by category (`/obj/structure` and `/obj/machinery` = 12px, `/obj/vehicle` = 13px, non-human `/mob/living` by `mob_size` = 5/8/12px) and automatic 16px edge-bridging between adjacent dense anchored structures.
     - Any `/atom/movable` with explicit non-default `bound_x`/`bound_y`/`bound_width`/`bound_height` uses its exact bounds in `dmrun_nav_box()` (covering sub-tile, rectangular, off-center, and multi-tile objects), and bounds extending beyond 1×1 turf are recognized in `dmrun_is_truly_oversized()`.
   - **Generic Floor-Trigger Discovery**: `dmrun_hazard_radius()` combines fast-path checks (`slippery`, `caltrop`, traps, mines, portals, anomalies, supermatter, fuel pools) with `dmrun_is_generic_floor_trigger()` — automatically discovering non-dense visible floor atoms that register one-shot `COMSIG_ATOM_ENTERED` handlers (via `connect_loc`, `RegisterSignal`, or `connect_loc_behalf` components) without false positives on benign floor items, scenery, conduits, decals, or stateful enter+exit turf trackers.

3. **Layer 3 — Pixel Movement & Hazard Runtime (`modular_dmrun/code/pixel_movement.dm` / 像素移动与触发运行时层)**
   - Swept AABB axis collision (`dmrun_sweep_axis`), sub-tile step integration (`dmrun_step_pixels`, `dmrun_step_direction`), corner-nudge doorway assist (`dmrun_corner_nudge_delta`), prone giant squeezing, pixel pull tethering, growth overlap depenetration (`dmrun_resolve_growth_overlap`), and vehicle stride/attachment syncing.
   - Localized, adjacent cross-turf, and oversized floor-hazard probing (`dmrun_probe_hazards`) plus targeted, re-entry-guarded signal dispatch (`dmrun_trigger_cross_turf_hazard` / `dmrun_dispatch_generic_floor_trigger`) that invokes only the touched hazard's own `COMSIG_ATOM_ENTERED` handler(s) — never broadcasting to unrelated turf listeners and never calling deprecated `/atom/movable/Crossed()`.

4. **Layer 4 — Thin Hooks in Upstream `code/` (`#ifdef DMRUN` / 上游薄钩子层)**
   - Small, isolated `#ifdef DMRUN` shims at upstream integration points that delegate immediately into `modular_dmrun/code/hooks_*.dm` and compile out cleanly under stock BYOND:
     - `modular_dmrun/code/hooks_core.dm` — projectiles, throwing, movement loops, tesla/energy balls, `force_move`, openspace.
     - `modular_dmrun/code/hooks_vehicles.dm` — vehicles, golfcart, mecha, riding.
     - `modular_dmrun/code/hooks_structures_combat.dm` — living defense/shove, timed actions, infrared, beams, items, explosions, slippery, squashable.
     - `modular_dmrun/code/hooks_movement_elevation.dm` — mob movement, living bump/pull/scale, `atoms_movable`, turf entry, click/reach/adjacent, tables/racks, climbable/elevation/climb_walkable, stairs, closets.
     - `modular_dmrun/code/hooks_components_combat.dm` — jetpack, boomerang, jousting, tackle, tether, chasm, parry, conveyor, leash, creature riding, drift, wrestling, shove AI, baseball bat, hostile mobs.
     - `modular_dmrun/code/hooks_machinery_world.dm` — gravity anomalies/bolts, scooter/speedwagon/clowncar/ATV, grapple gun, mulebot, cone/repulse spells, disposal bins, portable turrets, launch/quantum pads, doors/airlocks/windowdoors, scanner gate, immovable rod, fishing rod, medbeam, eggs.

---

## Zero-Conflict Upstream Merge Rules / 上游合并零冲突规范

- **No core logic in `code/` / 核心逻辑严禁写入 `code/`**: Put all pixel geometry, collision sweeps, caches, and hazard discovery in `modular_dmrun/code/`.
- **Prefer auto-derivation over `istype()` whitelists / 优先自动推导而非硬编码类型表**: Only add explicit `istype()` entries when an atom intentionally deviates from its sprite silhouette (e.g. full-tile 16px barriers). New upstream vehicles, machinery, structures, bosses, and `connect_loc` floor traps work automatically with zero edits.
- **Minimal `#ifdef DMRUN` footprint / 最小化条件编译侵入**: Guard every upstream hook with `#ifdef DMRUN`, avoid reformatting untouched upstream lines, and never change upstream proc signatures or base datum fields unless strictly required.
- **Include order / 编译顺序**: Include `modular_dmrun\code\*.dm` near the end of `tgstation.dme` (after `code/` and `modular_tianguan/`) so all upstream types, components, and `COMSIG_*` defines are already declared.

---

## Thin-Hook & Hot-Reload Conventions / 薄钩子与热重载约定

- **Thin-hook pattern / 薄钩子模板**:
  ```dm
  #ifdef DMRUN
  	if(dmrun_cell_movement_enabled())
  		return dmrun_in_pixel_reach(user, target, dmrun_reach_px(user), target, user)
  #endif
  ```
- **Hot-reload safety (`needs_reboot: []`) / 热重载安全规则**:
  - Do **not** add, remove, or rename global `var/global/...` variables, `/atom/movable` `var/tmp/dmrun_*` fields, `/datum/dmrun_edge_approach` fields, or `/datum/config_entry/flag/dmrun_pixel_movement`.
  - Store any new runtime caches, feature probe flags, or re-entry guards as `"__dmrun_*"` entries inside `dmrun_icon_cache`, and preserve them whenever `dmrun_get_cached_icon()` trims icon handles.
  - Keep all existing public `dmrun_*` proc names and parameter orders backwards-compatible.
  - Never call `/atom/movable/Crossed()` (which `CRASH()`es in TGStation); invoke registered `COMSIG_ATOM_ENTERED` handlers via `_signal_procs` directly.
