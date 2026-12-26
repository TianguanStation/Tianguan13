# `modular_dmrun/` — DMRun Pixel Runtime Architecture / DMRun 像素物理运行时架构

Top-level modular layer isolating **DMRun pixel-resolution movement, collision geometry, and floor-hazard detection** from upstream TGStation / TianGuan13 `code/`.  
顶层模块化目录，将 **DMRun 像素级移动、碰撞几何与地面触发检测** 与上游 TGStation / TianGuan13 `code/` 解耦，确保上游合并接近零冲突，并让未来新增的物品、载具、陷阱与 Boss 自动获得像素级支持。

---

## 4-Layer Architecture / 四层架构设计

1. **Layer 1 — Rust Native Engine (`dmrun` server / Rust 原生引擎层)**
   - Provides O(1) cached native pixel & analytical geometry primitives probed lazily via `dmrun_pixel_movement_enabled("pixel_ops_version")` (`dmrun_has_native_pixel_ops()` v2, `v3`, `v4`, `v5`):
     - `dmrun_native_icon_alpha_box` — tight non-transparent sprite alpha bounds.
     - `dmrun_native_atom_transform_box` — affine-transformed world-pixel AABB.
     - `dmrun_native_sprite_box_overlap` / `dmrun_native_sprite_ray_hit` — exact sprite-pixel overlap & raycast.
     - `dmrun_native_oversized_atoms` — spatial AABB lookup for oversized transforms / multi-tile sprites (`w > 32 || h >= 64`).
     - **v5 analytical geometry**: `dmrun_native_sweep_circle_aabb` (Minkowski rounded-box sweep with `ghost_mask` seam suppression), `dmrun_native_sweep_circle_circle`, and `dmrun_native_ray_aabb`.
   - All native calls degrade transparently to exact pure-DM fallbacks when running on older binaries or pure DM.

2. **Layer 2 — Pixel Geometry & 10-Bit Channels Core (`modular_dmrun/code/pixel_geometry.dm` / 像素几何与 10 位通道核心层)**
   - **Analytical Sweep & Query Primitives**: `dmrun_sweep_circle_aabb`, `dmrun_sweep_circle_circle`, `dmrun_circle_overlaps_aabb`, `dmrun_ray_aabb_hit_normal`, plus coordinate/distance/LOS helpers (`dmrun_pixel_x/y/dx/dy`, `dmrun_pixel_dist`, `dmrun_pixel_dir`, `dmrun_pixel_angle`, `dmrun_in_pixel_reach`, `dmrun_pixel_ray_clear`, `dmrun_find_arc_targets`).
   - **SS14 10-Bit Collision Channels & Hybrid `CanPass` Fast-Path**: `DMRUN_CH_OPAQUE`..`DMRUN_CH_DYNAMIC` bitmasks via `dmrun_atom_collision_layer()` and `dmrun_mover_collision_mask()`, paired with `dmrun_can_pass_fast()` — O(1) bitmask/pass_flags resolution for static walls, open floors, clutter, and non-dynamic structures, delegating stateful types in `dmrun_get_dynamic_canpass_typecache()` directly to `CanPass()`.
   - **SS14-Modeled 2.5D Archetypes & Unified Ground Circle**: `dmrun_collider_archetype()` classifies atoms into 6 deterministic archetypes (`FULL_TILE`, `BORDER`, `BASE_FOOTPRINT`, `MOB`, `FLOOR_TRIGGER`, `NONE`) backed by versioned caches (`DMRUN_COLLIDER_CACHE_VER = 3`) and strict separation between **unified ground movement/foot channels** (`dmrun_mob_circle` / `dmrun_living_nav_box` / `dmrun_foot_box` / `dmrun_nav_box` / `dmrun_composite_nav_box`) and **combat/raycast hurtboxes** (`dmrun_visual_box` / `dmrun_ray_hits_atom_normal`).
     - Living mobs move with a single unified circle (`dmrun_mob_circle`): standing `1x` humans use `(cx, cy - 4.5, r = 9)` (AABB `[-9, -14, +9, +5]`, boots flush at south wall, head non-blocking in air, `14px` corridor clearance, `10px` dual-railing clearance); lying/prone `1x` humans use centered `(cx, cy, r = 9)` (zero wall-embedding on knockdown/standup); `dmrun_foot_box()` delegates directly to `dmrun_living_nav_box()` so navigation, doors, fire, acid, chasms, and traps share one zero-inversion ground channel, while projectiles/throws still hit the full upright body (`[-7, -14, +7, +12]`).
     - Full-tile barriers (walls, closed doors, fulltile windows, grilles, fences, forcefields, vending, disposals) ALWAYS use sealed `±16px` geometric boxes in both movement and raycasts (zero sprite-alpha transparent-edge leaks); directional borders (windows, windoors, railings, border firedoors, flipped tables) use exact 2px edge slabs preserved under negative door pads.
     - Solid 2.5D objects (supermatter `±13px`, tables `±14px`, closets, body bags `±8px`, crates, trees, consoles, pods, vehicles, mechs) use declarative grounded footprints in `dmrun_get_base_footprint_typecache()`; unlisted `/obj/machinery`, `/obj/structure`, and non-human `/mob/living` derive type-stable half-extents once from `initial(icon)` / `initial(icon_state)` via `dmrun_derive_alpha_half()` (`0.44` width ratio on 32×48 tall structures, never flickering across live `icon_state` or `dir` switches).
     - Per-pixel sprite-alpha raycasting (`dmrun_native_sprite_ray_hit`) and sprite-alpha hazard overlap (`dmrun_native_sprite_box_overlap`) are strictly narrowed to truly oversized/irregular sprites (`dmrun_is_truly_oversized()`, e.g. `w > 32 || h >= 64` bosses and scaled non-spec entities). Normal `1x` floor hazards use deterministic geometric AABBs with SS14 `StepTrigger`-style minimum overlap (`dmrun_floor_hazard_contact` / `dmrun_box_hits_hazard`).
   - **Generic Floor-Trigger Discovery**: `dmrun_hazard_radius()` combines fast-path checks (`slippery`, `caltrop`, traps, mines, portals, anomalies, fuel pools) with cached `dmrun_is_generic_floor_trigger()` — automatically discovering non-dense visible floor atoms that register one-shot `COMSIG_ATOM_ENTERED` handlers without false positives on benign floor items, scenery, conduits, decals, or stateful enter+exit turf trackers.

3. **Layer 3 — Pixel Movement & Hazard Runtime (`modular_dmrun/code/pixel_movement.dm` / 像素移动与触发运行时层)**
   - SS14-modeled Circle Move-and-Slide (`dmrun_sweep_circle_aabb` / `dmrun_sweep_circle_circle` with neighbor `ghost_mask` seam suppression) for circular living mobs and mechs, plus swept AABB collision for crates, vehicles, and buckled composites; sub-tile step integration (`dmrun_step_pixels`, `dmrun_step_direction`), corner-nudge doorway assist (`dmrun_corner_nudge_delta`), prone giant squeezing, pixel pull tethering, growth overlap depenetration (`dmrun_resolve_growth_overlap`), and vehicle stride/attachment syncing.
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
