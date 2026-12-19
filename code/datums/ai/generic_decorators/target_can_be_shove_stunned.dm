/// Passes when shoving the target right now would knock them down rather than just push them back. In the future this could maybe check for any options, right now ti just checks from me to target
/datum/bt_node/decorator/target_can_be_shove_stunned
	/// Blackboard key holding the mob we would shove.
	var/target_key

/datum/bt_node/decorator/target_can_be_shove_stunned/check_condition(datum/ai_controller/controller)
	var/mob/living/living_pawn = controller.pawn
	var/mob/living/living_target = controller.blackboard[target_key]

	if(!isliving(living_pawn) || !isliving(living_target))
		return FALSE

	// Standing up, not ourselves, not sharing a turf. Also guarantees a real shove direction below.
	if(!living_pawn.can_disarm(living_target))
		return FALSE

	// Authoritative source for whether this pairing can hit something, is knockdown immune, or gets side kicked.
	var/shove_flags = living_target.get_shove_flags(living_pawn, null)
	if(!(shove_flags & SHOVE_CAN_HIT_SOMETHING))
		return FALSE
	if(shove_flags & (SHOVE_KNOCKDOWN_BLOCKED | SHOVE_CAN_KICK_SIDE))
		return FALSE

	return shove_will_knockdown(living_pawn, living_target)

/// Whether the target has nowhere to be pushed, which is what turns a shove into a knockdown. (and thus succesful)
/datum/bt_node/decorator/target_can_be_shove_stunned/proc/shove_will_knockdown(mob/living/living_pawn, mob/living/living_target)
	var/turf/target_turf = get_turf(living_target)
#ifdef DMRUN
	if(dmrun_cell_movement_enabled() && target_turf && living_target.dmrun_can_pixel_move())
		var/tx = dmrun_pixel_x(living_target)
		var/ty = dmrun_pixel_y(living_target)
		var/list/tbox = dmrun_nav_box(living_target, tx, ty)
		if(isnum(tx) && isnum(ty) && tbox)
			var/shove_angle
			if(dmrun_pixel_dx(living_pawn, living_target) || dmrun_pixel_dy(living_pawn, living_target))
				shove_angle = dmrun_pixel_angle(living_pawn, living_target)
			else
				shove_angle = dir2angle(get_dir(living_pawn.loc, living_target.loc) || living_pawn.dir)
			var/dx = round(sin(shove_angle) * 28, 1)
			var/dy = round(cos(shove_angle) * 28, 1)
			var/end_x = tx + dx
			var/end_y = ty + dy
			if(end_x < -16 || end_x > (world.maxx - 1) * ICON_SIZE_X + 15 || end_y < -16 || end_y > (world.maxy - 1) * ICON_SIZE_Y + 15)
				return TRUE
			var/x_left = tx - tbox[1]
			var/x_right = tbox[3] - tx
			var/y_bot = ty - tbox[2]
			var/y_top = tbox[4] - ty
			var/min_tx = clamp(floor((min(tx, end_x) - x_left + 16) / ICON_SIZE_X) + 1, max(1, target_turf.x - 2), min(world.maxx, target_turf.x + 2))
			var/min_ty = clamp(floor((min(ty, end_y) - y_bot + 16) / ICON_SIZE_Y) + 1, max(1, target_turf.y - 2), min(world.maxy, target_turf.y + 2))
			var/max_tx = clamp(floor((max(tx, end_x) + x_right + 16) / ICON_SIZE_X) + 1, max(1, target_turf.x - 2), min(world.maxx, target_turf.x + 2))
			var/max_ty = clamp(floor((max(ty, end_y) + y_top + 16) / ICON_SIZE_Y) + 1, max(1, target_turf.y - 2), min(world.maxy, target_turf.y + 2))
			var/list/scan_turfs = block(min_tx, min_ty, target_turf.z, max_tx, max_ty, target_turf.z)
			for(var/turf/T as anything in scan_turfs)
				if(T != target_turf && !T.CanPass(living_target, get_dir(T, target_turf)))
					var/tcx = (T.x - 1) * ICON_SIZE_X
					var/tcy = (T.y - 1) * ICON_SIZE_Y
					if(dmrun_ray_aabb_hit(tx, ty, end_x, end_y, tcx - 16 - x_right, tcy - 16 - y_top, tcx + 16 + x_left, tcy + 16 + y_bot))
						return TRUE
				for(var/atom/movable/M as anything in T.contents)
					if(M == living_target || M == living_pawn)
						continue
					if(!M.density && !(M.flags_1 & ON_BORDER_1) && !dmrun_is_nondense_blocker(M))
						continue
					var/is_border = dmrun_is_directional_border(M)
					var/check_dir = is_border ? M.dir : get_dir(M, living_target)
					if(M.CanPass(living_target, check_dir))
						continue
					var/list/m_boxes = dmrun_pixel_boxes(M)
					if(!m_boxes)
						continue
					for(var/list/obox as anything in m_boxes)
						if(dmrun_boxes_overlap(tbox, obox))
							var/ocx = (obox[1] + obox[3]) * 0.5
							var/ocy = (obox[2] + obox[4]) * 0.5
							if((tx - ocx) * dx + (ty - ocy) * dy > 0)
								continue
						if(dmrun_ray_aabb_hit(tx, ty, end_x, end_y, obox[1] - x_right, obox[2] - y_top, obox[3] + x_left, obox[4] + y_bot))
							return TRUE
			return FALSE
#endif
	var/shove_dir = get_dir(living_pawn.loc, living_target.loc)
	var/turf/shove_turf = get_step(target_turf, shove_dir)

	// Nothing behind them at all, so they've got nowhere to go.
	if(isnull(shove_turf))
		return TRUE

	// Passing the target as source_atom runs CanPass, which covers directional windows on the far turf.
	if(shove_turf.is_blocked_turf(source_atom = living_target))
		return TRUE

	// A border object on their own turf facing the way we'd shove stops them leaving it in the first place,
	// which is_blocked_turf() on the destination can't see.
	if(!(shove_dir in GLOB.cardinals))
		return FALSE
	for(var/obj/obj_content in target_turf)
		if((obj_content.flags_1 & ON_BORDER_1) && obj_content.dir == shove_dir && obj_content.density)
			return TRUE

	return FALSE
