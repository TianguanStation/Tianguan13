///
/// Quirk traits
///
/// Trait for quirk: Sodium Sensitivity
#define TRAIT_SALT_SENSITIVE 	"salt_sensitive"
/// Trait for quirk: Rad Fiend
#define TRAIT_RAD_FIEND 		"rad_fiend"
/// Trait for quirk: Ashen Resistance
#define TRAIT_ASHRESISTANCE		"ash_resistance"
/// Trait for quirk: Bloodsucker Fledgling
#define TRAIT_BLOODFLEDGE		"bloodfledge"
/// Trait for quirk: Silkspinner
#define TRAIT_ARACHNID			"arachnid"
/// Trait for quirk: Flutter
#define TRAIT_FLUTTER			"flutter"
/// Trait for quirk: Cursed Blood
#define TRAIT_CURSED_BLOOD		"cursed_blood"
/// Trait for quirk: Dorsualiphobic Augmentation
#define TRAIT_HIDE_BACKPACK		"hide_backpack"
/// Trait for quirk: Undeath
#define TRAIT_UNDEAD			"Undead"
/// Trait for quirk: Illuminated
#define TRAIT_COSGLOW			"cosmetic_glow"
/// Trait for quirk: Hallowed
#define TRAIT_HALLOWED			"hallowed"
/// Trait for quirk: Restorative Metabolism
#define TRAIT_RESTORATIVE_METABOLISM   "restorative_metabolism"
/// Trait for quirk: Flimsy
#define TRAIT_FLIMSY			"flimsy"
/// Trait for quirk: Gargoyle
#define TRAIT_GARGOYLE			"gargoyle"
/// Trait for quirk: Bane Syndrome
#define TRAIT_MASKED_MOOK		"masked_mook"
/// Trait for quirk: Tough
#define TRAIT_TOUGH				"tough"
/// Trait for quirk: Thirsty
#define TRAIT_THIRSTY			"thirsty"
/// Trait for quirk: Modular Limbs
#define TRAIT_MODULAR_LIMBS		"modular_limbs"
/// Trait for quirk: Vacuum Resistance
#define TRAIT_VACUUM_RESIST		"vacuum_resist"
/// Trait for quirk: Overweight
#define TRAIT_OVERWEIGHT		"overweight"
/// Trait for quirk: Trashcan
#define TRAIT_TRASHCAN			"trashcan"
/// Trait applied when the pressure resistance of the vacuum resistance quirk wears off (Reverted for now due to rules preventing this from being abused)
#define TRAIT_VACUUM_RESISTANCE_FATIGUE "vacuum_resist_fatigue"

///
// Mob Traits
///
/// Stops blood from regenerating naturally
#define TRAIT_NO_BLOOD_REGEN 		"no_blood_regen"
/// Caused by bloodfledge craving effect
#define TRAIT_BLOODFLEDGE_DESPERATE "bloodfledge_desperate"
/// Skip preference-driven Extra Inventory underwear drop/spawn during mid-round form swaps (e.g. Lycan transformation)
#define TRAIT_PRESERVE_WORN_UNDERWEAR "preserve_worn_underwear"

///
// Element traits
///
/// Trait used by the Chapel Weakness element
#define TRAIT_CHAPEL_WEAKNESS		"chapel_weakness"
/// Trait used by the Holy Water Weakness element
#define TRAIT_HOLYWATER_WEAKNESS	"holywater_weakness"
/// Trait used by Flutter Move element
#define TRAIT_FLUTTER_MOVE			"flutter_move"

// Cyborg traits
/// Any model that is a dogborg
#define TRAIT_R_DOGBORG "dogborg"

// METABOLISMS
// Various jobs on the station have historically had better reactions
// to various drinks and foodstuffs. Security liking donuts is a classic
// example. Through years of training/abuse, their livers have taken
// a liking to those substances. Steal a sec officer's liver, eat donuts good.

// These traits are applied to /obj/item/organ/liver
#define TRAIT_CARGO_METABOLISM "cargo_metabolism"

/// Trait for quirk: Skub Fan (pro-skub)
#define TRAIT_PRO_SKUB "pro_skub"
/// Trait for quirk: Skub Fan (anti-skub)
#define TRAIT_ANTI_SKUB "anti_skub"
