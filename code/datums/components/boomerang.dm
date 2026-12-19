// ZH EDIT - I18N CODEMOD - 玩家可见字符串已改写为 LANG()；请勿手改 key，见 modular_zh/modules/i18n/readme.md
///The cooldown period between last_boomerang_throw and its methods of implementing a rebound proc.
#define BOOMERANG_REBOUND_INTERVAL (1 SECONDS)
/**
 * If an ojvect is given the boomerang component, it should be thrown back to the thrower after either hitting its target, or landing on the thrown tile.
 * Thrown objects should be thrown back to the original thrower with this component, a number of tiles defined by boomerang_throw_range.
 */
/datum/component/boomerang
	///How far should the boomerang try to travel to return to the thrower?
	var/boomerang_throw_range = 3
	///If this boomerang is thrown, does it re-enable the throwers throw mode?
	var/thrower_easy_catch_enabled = FALSE
	///This cooldown prevents our 2 throwing signals from firing too often based on how we implement those signals within thrown impacts.
	COOLDOWN_DECLARE(last_boomerang_throw)
	///Adds an extra big of flavor text on examine.
	var/examine_message
#ifdef DMRUN
	/// Weakref to the mob the boomerang is actively homing back toward during return flight.
	var/tmp/datum/weakref/dmrun_homing_thrower
	/// Weakref to the active return /datum/thrownthing so steering stops when the throw ends.
	var/tmp/datum/weakref/dmrun_homing_throw
#endif

/datum/component/boomerang/Initialize(boomerang_throw_range, thrower_easy_catch_enabled, examine_message)
	. = ..()
	if(!isitem(parent)) //Only items support being thrown around like a boomerang, feel free to make this apply to humans later on.
		return COMPONENT_INCOMPATIBLE

	//Assignments
	if(boomerang_throw_range)
		src.boomerang_throw_range = boomerang_throw_range
	if(thrower_easy_catch_enabled)
		src.thrower_easy_catch_enabled = thrower_easy_catch_enabled
	if(examine_message)
		src.examine_message = examine_message

/datum/component/boomerang/RegisterWithParent()
	RegisterSignal(parent, COMSIG_MOVABLE_POST_THROW, PROC_REF(prepare_throw)) //Collect data on current thrower and the throwing datum
	RegisterSignal(parent, COMSIG_MOVABLE_THROW_LANDED, PROC_REF(return_missed_throw))
	RegisterSignal(parent, COMSIG_MOVABLE_IMPACT, PROC_REF(return_hit_throw))
	if(examine_message)
		RegisterSignal(parent, COMSIG_ATOM_EXAMINE, PROC_REF(on_examine))

/datum/component/boomerang/UnregisterFromParent()
	UnregisterSignal(parent, list(COMSIG_MOVABLE_POST_THROW, COMSIG_MOVABLE_THROW_LANDED, COMSIG_MOVABLE_IMPACT, COMSIG_ATOM_EXAMINE))
#ifdef DMRUN
	dmrun_stop_homing()
#endif

/**
 * Proc'd before the first thrown is performed in order to gather information regarding each throw as well as handle throw_mode as necessary.
 * * source: Datum src from original signal call.
 * * thrown_thing: The thrownthing datum from the parent object's latest throw. Updates thrown_boomerang.
 * * spin: Carry over from POST_THROW, the speed of rotation on the boomerang when thrown.
 */
/datum/component/boomerang/proc/prepare_throw(datum/source, datum/thrownthing/throwingdatum, spin)
	SIGNAL_HANDLER
	var/mob/thrower = throwingdatum?.get_thrower()
	if(thrower_easy_catch_enabled && iscarbon(thrower))
		var/mob/living/carbon/carbon_mob = thrower
		carbon_mob.throw_mode_on(THROW_MODE_TOGGLE)

/datum/component/boomerang/proc/on_examine(datum/source, mob/user, list/examine_list)
	SIGNAL_HANDLER
	examine_list += examine_message

/**
 * Proc that triggers when the thrown boomerang hits an object.
 * * source: Datum src from original signal call.
 * * hit_atom: The atom that has been hit by the boomerang component.
 * * init_throwing_datum: The thrownthing datum that originally impacted the object, that we use to build the new throwing datum for the rebound.
 */
/datum/component/boomerang/proc/return_hit_throw(datum/source, atom/hit_atom, datum/thrownthing/init_throwing_datum, caught)
	SIGNAL_HANDLER
#ifdef DMRUN
	dmrun_stop_homing()
#endif
	if (!COOLDOWN_FINISHED(src, last_boomerang_throw) || caught)
		return
	aerodynamic_swing(init_throwing_datum)

/**
 * Proc that triggers when the thrown boomerang does not hit a target.
 * * source: Datum src from original signal call.
 * * throwing_datum: The thrownthing datum that originally impacted the object, that we use to build the new throwing datum for the rebound.
 */
/datum/component/boomerang/proc/return_missed_throw(datum/source, datum/thrownthing/throwingdatum)
	SIGNAL_HANDLER
#ifdef DMRUN
	dmrun_stop_homing()
#endif
	if(!COOLDOWN_FINISHED(src, last_boomerang_throw))
		return
	aerodynamic_swing(throwingdatum)

/**
 * Proc that triggers when the thrown boomerang has been fully thrown, rethrowing the boomerang back to the thrower, and producing visible feedback.
 * * throwing_datum: The thrownthing datum that originally impacted the object, that we use to build the new throwing datum for the rebound.
 * * hit_atom: The atom that has been hit by the boomerang'd object.
 */
/datum/component/boomerang/proc/aerodynamic_swing(datum/thrownthing/throwingdatum)
	var/mob/thrown_by = throwingdatum?.get_thrower()
	var/obj/item/true_parent = parent
	if(istype(thrown_by))
#ifdef DMRUN
		if(dmrun_cell_movement_enabled())
			addtimer(CALLBACK(src, PROC_REF(dmrun_launch_return), WEAKREF(thrown_by), throwingdatum.speed), 0.1 SECONDS)
		else
			addtimer(CALLBACK(true_parent, TYPE_PROC_REF(/atom/movable, throw_at), thrown_by, boomerang_throw_range, throwingdatum.speed, thrown_by, TRUE), 0.1 SECONDS)
#else
		addtimer(CALLBACK(true_parent, TYPE_PROC_REF(/atom/movable, throw_at), thrown_by, boomerang_throw_range, throwingdatum.speed, thrown_by, TRUE), 0.1 SECONDS)
#endif
		COOLDOWN_START(src, last_boomerang_throw, BOOMERANG_REBOUND_INTERVAL)
	true_parent.visible_message(
		span_danger(LANG("datum.b10cd60b03263140", list(true_parent, thrown_by))),
		span_danger(LANG("datum.d891218a77dc1c68", list(true_parent))),
		span_hear(LANG("datum.43b941a120010eac", null)),
	)

#ifdef DMRUN
/datum/component/boomerang/proc/dmrun_launch_return(datum/weakref/thrower_ref, return_speed)
	if(QDELETED(src) || QDELETED(parent))
		return
	var/mob/thrown_by = thrower_ref?.resolve()
	var/obj/item/true_parent = parent
	if(!istype(thrown_by) || !isturf(true_parent.loc))
		return
	true_parent.throw_at(thrown_by, boomerang_throw_range, return_speed, thrown_by, TRUE)
	if(!QDELETED(true_parent) && true_parent.throwing?.dmrun_pixel_active)
		dmrun_homing_thrower = thrower_ref
		dmrun_homing_throw = WEAKREF(true_parent.throwing)
		RegisterSignal(true_parent, COMSIG_DMRUN_PIXEL_STEP, PROC_REF(dmrun_steer_return), TRUE)
		RegisterSignal(true_parent, COMSIG_MOVABLE_MOVED, PROC_REF(dmrun_steer_return), TRUE)

/datum/component/boomerang/proc/dmrun_stop_homing()
	if(dmrun_homing_throw || dmrun_homing_thrower)
		dmrun_homing_throw = null
		dmrun_homing_thrower = null
		if(parent && !QDELETED(parent))
			UnregisterSignal(parent, list(COMSIG_DMRUN_PIXEL_STEP, COMSIG_MOVABLE_MOVED))

/datum/component/boomerang/proc/dmrun_steer_return(atom/movable/source)
	SIGNAL_HANDLER
	if(!dmrun_cell_movement_enabled())
		dmrun_stop_homing()
		return
	var/datum/thrownthing/active_throw = dmrun_homing_throw?.resolve()
	var/mob/thrown_by = dmrun_homing_thrower?.resolve()
	if(!active_throw || source.throwing != active_throw || !active_throw.dmrun_pixel_active || !istype(thrown_by) || !isturf(source.loc) || source.z != thrown_by.z)
		dmrun_stop_homing()
		return
	var/tx = dmrun_pixel_x(thrown_by)
	var/ty = dmrun_pixel_y(thrown_by)
	var/sx = dmrun_pixel_x(source)
	var/sy = dmrun_pixel_y(source)
	if(!isnum(tx) || !isnum(ty) || !isnum(sx) || !isnum(sy))
		return
	var/dx = tx - sx
	var/dy = ty - sy
	var/dist = sqrt(dx * dx + dy * dy)
	if(dist > 0)
		active_throw.dmrun_vx = dx / dist
		active_throw.dmrun_vy = dy / dist
		active_throw.dmrun_target_px = tx
		active_throw.dmrun_target_py = ty
		active_throw.dmrun_target_dist = min(active_throw.maxrange * ICON_SIZE_ALL, active_throw.dmrun_px_travelled + dist)
#endif

#undef BOOMERANG_REBOUND_INTERVAL
