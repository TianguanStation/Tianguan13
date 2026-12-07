/datum/unit_test/tianguan_battle_music/Run()
	var/mob/living/carbon/human/attacker = allocate(/mob/living/carbon/human)
	var/mob/living/carbon/human/victim = allocate(/mob/living/carbon/human)
	var/datum/component/battle_music/attacker_music = attacker.AddComponent(/datum/component/battle_music, 'sound/music/boss/bdm_boss.ogg')
	var/datum/component/battle_music/victim_music = victim.AddComponent(/datum/component/battle_music, 'sound/music/boss/hiero_boss.ogg')
	TEST_ASSERT(attacker_music && victim_music, "Both mobs should receive a battle music component")
	TEST_ASSERT_NOTEQUAL(attacker_music.sound_channel, victim_music.sound_channel, "Each component needs its own channel")

	SEND_SIGNAL(attacker, COMSIG_MOB_DEALT_COMBAT_DAMAGE, victim, 0)
	SEND_SIGNAL(victim, COMSIG_MOB_AFTER_APPLY_DAMAGE, 10, STAMINA)
	TEST_ASSERT_NULL(attacker_music.music_until, "A blocked attack must leave the attacker's music stopped")
	TEST_ASSERT_NULL(victim_music.music_until, "Stamina damage must leave the victim's music stopped")

	var/obj/item/crowbar/weapon = allocate(/obj/item/crowbar)
	weapon.force = 10
	var/damage_dealt = victim.attacked_by(weapon, attacker, list(), list())
	TEST_ASSERT(damage_dealt > 0, "A hit with the test weapon should deal damage")
	TEST_ASSERT_NOTNULL(attacker_music.music_until, "Confirmed damage starts the attacker's music")
	TEST_ASSERT_NOTNULL(victim_music.music_until, "Confirmed damage starts the victim's music")

	var/turf/attacker_turf = get_turf(attacker)
	var/other_z = attacker_turf.z == 1 ? 2 : 1
	var/turf/other_level = locate(attacker_turf.x, attacker_turf.y, other_z)
	TEST_ASSERT_NOTNULL(other_level, "The cross-level test requires another map layer")
	TEST_ASSERT_EQUAL(attacker_music.distance_to(other_level), INFINITY, "Identical XY coordinates on another level are out of range")

	attacker_music.music_until = world.time
	TEST_ASSERT(victim_music.is_best_source_for(attacker_turf), "An expired track must not suppress another audible source")
	deltimer(attacker_music.loop_timer)
	attacker_music.on_track_end()
	TEST_ASSERT_NULL(attacker_music.music_until, "A completed track must stop outside combat mode")
	TEST_ASSERT(!(attacker_music in GLOB.battle_music_sources), "A completed track must leave the list of active sources")
