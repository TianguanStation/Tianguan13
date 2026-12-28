/datum/gas_reaction/standard/water_vapor/init_factors()
	factor = list(
		/datum/gas/water_vapor = LANG("manual.atmos_rf_water_vapor_water_vapor", list(MOLES_GAS_VISIBLE)),
		"Temperature" = LANG("manual.atmos_rf_water_vapor_temp", list(WATER_VAPOR_DEPOSITION_POINT, WATER_VAPOR_CONDENSATION_POINT)),
		"Location" = LANG("manual.atmos_rf_water_vapor_location", null),
	)

/datum/gas_reaction/standard/miaster/init_factors()
	factor = list(
		/datum/gas/miasma = LANG("manual.atmos_rf_miaster_miasma", list(MIASTER_STERILIZATION_TEMP)),
		/datum/gas/oxygen = LANG("manual.atmos_rf_miaster_oxygen", null),
		"Temperature" = LANG("manual.atmos_rf_miaster_temp", null),
		"Energy" = LANG("manual.atmos_rf_miaster_energy", list(MIASTER_STERILIZATION_ENERGY)),
	)

/datum/gas_reaction/standard/plasmafire/init_factors()
	factor = list(
		/datum/gas/oxygen = LANG("manual.atmos_rf_plasmafire_oxygen", list(OXYGEN_BURN_RATIO_BASE, PLASMA_MINIMUM_BURN_TEMPERATURE, OXYGEN_BURN_RATIO_BASE - 1, PLASMA_UPPER_TEMPERATURE, PLASMA_OXYGEN_FULLBURN)),
		/datum/gas/plasma = LANG("manual.atmos_rf_plasmafire_plasma", list(PLASMA_MINIMUM_BURN_TEMPERATURE, PLASMA_UPPER_TEMPERATURE)),
		/datum/gas/tritium = LANG("manual.atmos_rf_plasmafire_tritium", null),
		/datum/gas/water_vapor = LANG("manual.atmos_rf_plasmafire_water_vapor", null),
		/datum/gas/carbon_dioxide = LANG("manual.atmos_rf_plasmafire_co2", null),
		"Temperature" = LANG("manual.atmos_rf_plasmafire_temp", list(PLASMA_MINIMUM_BURN_TEMPERATURE, PLASMA_UPPER_TEMPERATURE)),
		"Energy" = LANG("manual.atmos_rf_plasmafire_energy", list(FIRE_PLASMA_ENERGY_RELEASED)),
	)

/datum/gas_reaction/standard/h2fire/init_factors()
	factor = list(
		/datum/gas/oxygen = LANG("manual.atmos_rf_h2fire_oxygen", list(HYDROGEN_OXYGEN_FULLBURN)),
		/datum/gas/hydrogen = LANG("manual.atmos_rf_h2fire_hydrogen", null),
		/datum/gas/water_vapor = LANG("manual.atmos_rf_h2fire_water_vapor", null),
		"Temperature" = LANG("manual.atmos_rf_min_temp_to_occur", list(FIRE_MINIMUM_TEMPERATURE_TO_EXIST)),
		"Energy" = LANG("manual.atmos_rf_h2fire_energy", list(FIRE_HYDROGEN_ENERGY_RELEASED)),
	)

/datum/gas_reaction/standard/tritfire/init_factors()
	factor = list(
		/datum/gas/oxygen = LANG("manual.atmos_rf_tritfire_oxygen", list(TRITIUM_OXYGEN_FULLBURN)),
		/datum/gas/tritium = LANG("manual.atmos_rf_tritfire_tritium", null),
		/datum/gas/water_vapor = LANG("manual.atmos_rf_tritfire_water_vapor", null),
		"Temperature" = LANG("manual.atmos_rf_min_temp_to_occur", list(FIRE_MINIMUM_TEMPERATURE_TO_EXIST)),
		"Energy" = LANG("manual.atmos_rf_tritfire_energy", list(FIRE_TRITIUM_ENERGY_RELEASED)),
		"Radiation" = LANG("manual.atmos_rf_tritfire_radiation", null),
	)

/datum/gas_reaction/standard/freonfire/init_factors()
	factor = list(
		/datum/gas/oxygen = LANG("manual.atmos_rf_freonfire_oxygen", list(OXYGEN_BURN_RATIO_BASE, FREON_LOWER_TEMPERATURE, OXYGEN_BURN_RATIO_BASE - 1, FREON_MAXIMUM_BURN_TEMPERATURE, FREON_OXYGEN_FULLBURN)),
		/datum/gas/freon = LANG("manual.atmos_rf_freonfire_freon", list(FREON_MAXIMUM_BURN_TEMPERATURE)),
		/datum/gas/carbon_dioxide = LANG("manual.atmos_rf_freonfire_co2", null),
		"Temperature" = LANG("manual.atmos_rf_temp_between_k_period", list(FREON_LOWER_TEMPERATURE, FREON_MAXIMUM_BURN_TEMPERATURE)),
		"Energy" = LANG("manual.atmos_rf_freonfire_energy", list(FIRE_FREON_ENERGY_CONSUMED)),
		"Hot Ice" = LANG("manual.atmos_rf_freonfire_hot_ice", list(HOT_ICE_FORMATION_MINIMUM_TEMPERATURE, HOT_ICE_FORMATION_MAXIMUM_TEMPERATURE)),
	)


/datum/gas_reaction/standard/nitrousformation/init_factors()
	factor = list(
		/datum/gas/oxygen = LANG("manual.atmos_rf_n2o_form_oxygen", null),
		/datum/gas/nitrogen = LANG("manual.atmos_rf_n2o_form_nitrogen", null),
		/datum/gas/bz = LANG("manual.atmos_rf_n2o_form_bz", null),
		/datum/gas/nitrous_oxide = LANG("manual.atmos_rf_n2o_form_n2o", null),
		"Temperature" = LANG("manual.atmos_rf_temp_between_k", list(N2O_FORMATION_MIN_TEMPERATURE, N2O_FORMATION_MAX_TEMPERATURE)),
		"Energy" = LANG("manual.atmos_rf_n2o_form_energy", list(N2O_FORMATION_ENERGY)),
	)

/datum/gas_reaction/standard/nitrous_decomp/init_factors()
	factor = list(
		/datum/gas/nitrous_oxide = LANG("manual.atmos_rf_n2o_decomp_n2o", list(MINIMUM_MOLE_COUNT * 2)), //okay this one isn't made into a define yet.
		/datum/gas/oxygen = LANG("manual.atmos_rf_n2o_decomp_oxygen", null),
		/datum/gas/nitrogen = LANG("manual.atmos_rf_n2o_decomp_nitrogen", null),
		"Temperature" = LANG("manual.atmos_rf_n2o_decomp_temp", list(N2O_DECOMPOSITION_MIN_TEMPERATURE, N2O_DECOMPOSITION_MAX_TEMPERATURE)),
		"Energy" = LANG("manual.atmos_rf_n2o_decomp_energy", list(N2O_DECOMPOSITION_ENERGY)),
	)

/datum/gas_reaction/standard/bzformation/init_factors()
	factor = list(
		/datum/gas/plasma = LANG("manual.atmos_rf_bz_form_plasma", null),
		/datum/gas/nitrous_oxide = LANG("manual.atmos_rf_bz_form_n2o", null),
		/datum/gas/bz = LANG("manual.atmos_rf_bz_form_bz", null),
		/datum/gas/nitrogen = LANG("manual.atmos_rf_bz_form_nitrogen", null),
		/datum/gas/oxygen = LANG("manual.atmos_rf_bz_form_oxygen", null),
		"Energy" = LANG("manual.atmos_rf_bz_form_energy", list(BZ_FORMATION_ENERGY, N2O_DECOMPOSITION_ENERGY)),
	)

/datum/gas_reaction/standard/pluox_formation/init_factors()
	factor = list(
		/datum/gas/carbon_dioxide = LANG("manual.atmos_rf_pluox_form_co2", null),
		/datum/gas/oxygen = LANG("manual.atmos_rf_pluox_form_oxygen", null),
		/datum/gas/tritium = LANG("manual.atmos_rf_pluox_form_tritium", null),
		/datum/gas/pluoxium = LANG("manual.atmos_rf_pluox_form_pluoxium", null),
		/datum/gas/hydrogen = LANG("manual.atmos_rf_pluox_form_hydrogen", null),
		"Energy" = LANG("manual.atmos_rf_pluox_form_energy", list(PLUOXIUM_FORMATION_ENERGY)),
		"Temperature" = LANG("manual.atmos_rf_temp_between_k", list(PLUOXIUM_FORMATION_MIN_TEMP, PLUOXIUM_FORMATION_MAX_TEMP)),
	)

/datum/gas_reaction/standard/nitrium_formation/init_factors()
	factor = list(
		/datum/gas/bz = LANG("manual.atmos_rf_nitrium_form_bz", null),
		/datum/gas/tritium = LANG("manual.atmos_rf_nitrium_form_tritium", null),
		/datum/gas/nitrogen = LANG("manual.atmos_rf_nitrium_form_nitrogen", null),
		/datum/gas/nitrium = LANG("manual.atmos_rf_nitrium_form_nitrium", null),
		"Temperature" = LANG("manual.atmos_rf_temp_above_k", list(NITRIUM_FORMATION_MIN_TEMP)),
		"Energy" = LANG("manual.atmos_rf_nitrium_form_energy", list(NITRIUM_FORMATION_ENERGY)),
	)

/datum/gas_reaction/standard/nitrium_decomposition/init_factors()
	factor = list(
		/datum/gas/oxygen = LANG("manual.atmos_rf_nitrium_decomp_oxygen", list(MINIMUM_MOLE_COUNT)),
		/datum/gas/nitrium = LANG("manual.atmos_rf_nitrium_decomp_nitrium", null),
		/datum/gas/hydrogen = LANG("manual.atmos_rf_nitrium_decomp_hydrogen", null),
		/datum/gas/nitrogen = LANG("manual.atmos_rf_nitrium_decomp_nitrogen", null),
		"Temperature" = LANG("manual.atmos_rf_nitrium_decomp_temp", list(NITRIUM_DECOMPOSITION_MAX_TEMP)),
		"Energy" = LANG("manual.atmos_rf_nitrium_decomp_energy", list(NITRIUM_DECOMPOSITION_ENERGY)),
	)

/datum/gas_reaction/standard/freonformation/init_factors()
	factor = list(
		/datum/gas/plasma = LANG("manual.atmos_rf_freon_form_plasma", null),
		/datum/gas/carbon_dioxide = LANG("manual.atmos_rf_freon_form_co2", null),
		/datum/gas/bz = LANG("manual.atmos_rf_freon_form_bz", null),
		/datum/gas/freon = LANG("manual.atmos_rf_freon_form_freon", null),
		"Energy" = LANG("manual.atmos_rf_freon_form_energy", null), // I don't know why the energy release is also a sigmoidal function, but it should really just be constant to be honest.
		"Temperature" = LANG("manual.atmos_rf_freon_form_temp", list(FIRE_MINIMUM_TEMPERATURE_TO_EXIST + 100)),
	)

/datum/gas_reaction/standard/nobliumformation/init_factors()
	factor = list(
		/datum/gas/nitrogen = LANG("manual.atmos_rf_noblium_form_nitrogen", null),
		/datum/gas/tritium = LANG("manual.atmos_rf_noblium_form_tritium", null),
		/datum/gas/hypernoblium = LANG("manual.atmos_rf_noblium_form_noblium", null),
		"Energy" = LANG("manual.atmos_rf_noblium_form_energy", list(NOBLIUM_FORMATION_ENERGY)),
		/datum/gas/bz = LANG("manual.atmos_rf_noblium_form_bz", null),
		"Temperature" = LANG("manual.atmos_rf_temp_between_k", list(NOBLIUM_FORMATION_MIN_TEMP, NOBLIUM_FORMATION_MAX_TEMP)),
	)

/datum/gas_reaction/standard/halon_o2removal/init_factors()
	factor = list(
		/datum/gas/halon = LANG("manual.atmos_rf_halon_halon", null),
		/datum/gas/oxygen = LANG("manual.atmos_rf_halon_oxygen", null),
		/datum/gas/carbon_dioxide = LANG("manual.atmos_rf_halon_co2", null),
		"Energy" = LANG("manual.atmos_rf_halon_energy", list(HALON_COMBUSTION_ENERGY)),
		"Temperature" = LANG("manual.atmos_rf_halon_temp", list(FIRE_MINIMUM_TEMPERATURE_TO_EXIST)),
	)

/datum/gas_reaction/standard/healium_formation/init_factors()
	factor = list(
		/datum/gas/bz = LANG("manual.atmos_rf_healium_form_bz", null),
		/datum/gas/freon = LANG("manual.atmos_rf_healium_form_freon", null),
		/datum/gas/healium = LANG("manual.atmos_rf_healium_form_healium", null),
		"Temperature" = LANG("manual.atmos_rf_healium_form_temp", list(HEALIUM_FORMATION_MIN_TEMP, HEALIUM_FORMATION_MAX_TEMP)),
		"Energy" = LANG("manual.atmos_rf_healium_form_energy", list(HEALIUM_FORMATION_ENERGY / 3)),
	)

/datum/gas_reaction/standard/zauker_formation/init_factors()
	factor = list(
		/datum/gas/hypernoblium = LANG("manual.atmos_rf_zauker_form_noblium", null),
		/datum/gas/nitrium = LANG("manual.atmos_rf_zauker_form_nitrium", null),
		/datum/gas/zauker = LANG("manual.atmos_rf_zauker_form_zauker", null),
		"Temperature" = LANG("manual.atmos_rf_zauker_form_temp", list(ZAUKER_FORMATION_MIN_TEMPERATURE, ZAUKER_FORMATION_MAX_TEMPERATURE)),
		"Energy" = LANG("manual.atmos_rf_zauker_form_energy", list(2 * ZAUKER_FORMATION_ENERGY)),
	)

/datum/gas_reaction/standard/zauker_decomp/init_factors() //Fixed reaction rate
	factor = list(
		/datum/gas/zauker = LANG("manual.atmos_rf_zauker_decomp_zauker", list(ZAUKER_DECOMPOSITION_MAX_RATE SECONDS / SSair.wait)),
		/datum/gas/nitrogen = LANG("manual.atmos_rf_zauker_decomp_nitrogen", list(MINIMUM_MOLE_COUNT)),
		/datum/gas/oxygen = LANG("manual.atmos_rf_zauker_decomp_oxygen", null),
		"Energy" = LANG("manual.atmos_rf_zauker_decomp_energy", list(ZAUKER_DECOMPOSITION_ENERGY)),
	)

/datum/gas_reaction/standard/proto_nitrate_formation/init_factors()
	factor = list(
		/datum/gas/pluoxium = LANG("manual.atmos_rf_pn_form_pluoxium", null),
		/datum/gas/hydrogen = LANG("manual.atmos_rf_pn_form_hydrogen", null),
		/datum/gas/proto_nitrate = LANG("manual.atmos_rf_pn_form_pn", null),
		"Energy" = LANG("manual.atmos_rf_pn_form_energy", list(PN_FORMATION_ENERGY / 2.2)),
		"Temperature" = LANG("manual.atmos_rf_pn_form_temp", list(PN_FORMATION_MIN_TEMPERATURE, PN_FORMATION_MAX_TEMPERATURE)),
	)

/datum/gas_reaction/standard/proto_nitrate_hydrogen_response/init_factors() // Fixed reaction rate
	factor = list(
		/datum/gas/hydrogen = LANG("manual.atmos_rf_pn_h2_hydrogen", list(PN_HYDROGEN_CONVERSION_THRESHOLD)),
		/datum/gas/proto_nitrate = LANG("manual.atmos_rf_pn_h2_pn", list(MINIMUM_MOLE_COUNT, PN_HYDROGEN_CONVERSION_MAX_RATE * 0.5 SECONDS / SSair.wait)),
		"Energy" = LANG("manual.atmos_rf_pn_h2_energy", list(PN_HYDROGEN_CONVERSION_ENERGY * 2)),
	)

/datum/gas_reaction/standard/proto_nitrate_tritium_response/init_factors()
	factor = list(
		/datum/gas/tritium = LANG("manual.atmos_rf_pn_trit_tritium", null),
		/datum/gas/proto_nitrate = LANG("manual.atmos_rf_pn_trit_pn", null),
		/datum/gas/hydrogen = LANG("manual.atmos_rf_pn_trit_hydrogen", null),
		"Energy" = LANG("manual.atmos_rf_pn_trit_energy", list(PN_TRITIUM_CONVERSION_ENERGY / 2)),
		"Radiation" = LANG("manual.atmos_rf_pn_trit_radiation", null),
	)

/datum/gas_reaction/standard/proto_nitrate_bz_response/init_factors()
	factor = list(
		/datum/gas/proto_nitrate = LANG("manual.atmos_rf_pn_bz_pn", list(MINIMUM_MOLE_COUNT)),
		/datum/gas/bz = LANG("manual.atmos_rf_pn_bz_bz", null),
		/datum/gas/nitrogen = LANG("manual.atmos_rf_pn_bz_nitrogen", null),
		/datum/gas/helium = LANG("manual.atmos_rf_pn_bz_helium", null),
		/datum/gas/plasma = LANG("manual.atmos_rf_pn_bz_plasma", null),
		"Energy" = LANG("manual.atmos_rf_pn_bz_energy", list(PN_BZASE_ENERGY)),
		"Radiation" = LANG("manual.atmos_rf_pn_bz_radiation", null),
		"Hallucinations" = LANG("manual.atmos_rf_pn_bz_hallucinations", null),
		"Nuclear Particles" = LANG("manual.atmos_rf_pn_bz_nuclear_particles", list(2 * PN_BZASE_NUCLEAR_PARTICLE_MAXIMUM)),
		"Temperature" = LANG("manual.atmos_rf_temp_between_k_period", list(PN_BZASE_MIN_TEMP, PN_BZASE_MAX_TEMP)),
	)

/datum/gas_reaction/standard/antinoblium_replication/init_factors()
	factor = list(
		/datum/gas/antinoblium = LANG("manual.atmos_rf_antinoblium_antinoblium", list(MOLES_GAS_VISIBLE)),
		"Temperature" = LANG("manual.atmos_rf_temp_above_k_period", list(REACTION_OPPRESSION_MIN_TEMP)),
	)
