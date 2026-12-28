/proc/getviewsize(view = world.view)
	SHOULD_BE_PURE(TRUE)

	if(isnum(view))
		//resetting back to 0- this is the same as just checking !view but we want to be clear the point of the check.
		if(view == 0)
			return list(0, 0)
		var/totalviewrange = (view < 0 ? -1 : 1) + 2 * view
		return list(totalviewrange, totalviewrange)
	else
		var/list/viewrangelist = splittext(view, "x")
		return list(text2num(viewrangelist[1]), text2num(viewrangelist[2]))

// Cached for speed as its used in mirages and such
/proc/maxviewdist(view = LARGEST_VIEWPORT_SIZE)
	var/static/per_view = list()
	if (!per_view[view])
		per_view[view] = max(getviewsize(view))
	return per_view[view]

/// Takes a string or num view, and converts it to pixel width/height in a list(pixel_width, pixel_height)
/proc/view_to_pixels(view)
	if(!view)
		return list(0, 0)
	var/list/view_info = getviewsize(view)
	view_info[1] *= ICON_SIZE_X
	view_info[2] *= ICON_SIZE_Y
	return view_info

/**
* Frustrated with bugs in can_see(), this instead uses viewers for a much more effective approach.
* ### Things to note:
* - Src/source must be a mob. `viewers()` returns mobs.
* - Adjacent objects are always considered visible.
*/

/// The default tile-distance between two atoms for one to consider the other as visible.
#define DEFAULT_SIGHT_DISTANCE 7

/// Basic check to see if the src object can see the target object.
#define CAN_I_SEE(target) ((src in viewers(DEFAULT_SIGHT_DISTANCE, target)) || in_range(target, src))


/// Checks the visibility between two other objects.
#define CAN_THEY_SEE(target, source) ((source in viewers(DEFAULT_SIGHT_DISTANCE, target)) || in_range(target, source))


/// Further checks distance between source and target.
#define CAN_SEE_RANGED(target, source, dist) ((source in viewers(dist, target)) || in_range(target, source))

/**
 * Checks whether `target` is within `viewer`'s visible viewport bounds on the same z-level.
 * Respects widescreen/custom `client.view` sizes (e.g. `"21x15"`), sub-tile `step_x`/`step_y`
 * movement offsets, and `client` camera pixel shifts (`pixel_x`/`pixel_y`/`pixel_w`/`pixel_z`)
 * when viewing from `viewer`.
 */
/proc/in_client_view_range(mob/viewer, atom/target, client/viewing_client)
	if(!viewer || !target)
		return FALSE
	var/turf/viewer_turf = get_turf(viewer)
	var/turf/target_turf = get_turf(target)
	if(!viewer_turf || !target_turf || viewer_turf.z != target_turf.z)
		return FALSE
	if(!viewing_client)
		viewing_client = GET_CLIENT(viewer)
	var/view_spec = viewing_client?.view || DEFAULT_SIGHT_DISTANCE
	var/list/view_dims = getviewsize(view_spec)
	var/half_x = (length(view_dims) >= 1 && isnum(view_dims[1])) ? floor(view_dims[1] / 2) : DEFAULT_SIGHT_DISTANCE
	var/half_y = (length(view_dims) >= 2 && isnum(view_dims[2])) ? floor(view_dims[2] / 2) : DEFAULT_SIGHT_DISTANCE
	var/px_shift = viewer.step_x
	var/py_shift = viewer.step_y
	if(istype(viewing_client, /client) && (!viewing_client.eye || viewing_client.eye == viewer))
		px_shift += viewing_client.pixel_x + viewing_client.pixel_w
		py_shift += viewing_client.pixel_y + viewing_client.pixel_z
	var/min_x = viewer_turf.x - half_x - (px_shift < 0 ? ROUND_UP(-px_shift / ICON_SIZE_X) : 0)
	var/max_x = viewer_turf.x + half_x + (px_shift > 0 ? ROUND_UP(px_shift / ICON_SIZE_X) : 0)
	var/min_y = viewer_turf.y - half_y - (py_shift < 0 ? ROUND_UP(-py_shift / ICON_SIZE_Y) : 0)
	var/max_y = viewer_turf.y + half_y + (py_shift > 0 ? ROUND_UP(py_shift / ICON_SIZE_Y) : 0)
	return target_turf.x >= min_x && target_turf.x <= max_x && target_turf.y >= min_y && target_turf.y <= max_y
