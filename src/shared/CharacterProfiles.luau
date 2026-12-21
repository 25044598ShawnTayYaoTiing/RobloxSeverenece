--!strict

export type CharacterAppearance = {
	gender: string, -- "Male" | "Female"
	skin: { number },
	hairColor: { number },
	hairStyle: string, -- "Parted" | "ShortParted" | "CloseCrop" | "SweptSilver" | "Bun" | "Bob" | "Shoulder"
	suitColor: { number },
	shirtColor: { number },
	pantsColor: { number },
	tieColor: { number }?,
	cardColor: { number }, -- blank solid blue or white keycard
	idlePose: string, -- "Idle" | "SternIdle" | "Work" | "Sit"
	expression: string, -- "Stern" | "Neutral" | "Warm" | "Anxious"
	promptName: string,
}

local CharacterProfiles = {}

-- Severance-inspired retro-corporate R6 wardrobes (plain dark suits, crisp collars, muted knits, blank keycard lanyards)
CharacterProfiles.BY_ID = {
	npc_receptionist = {
		gender = "Female",
		skin = { 236, 206, 184 },
		hairColor = { 56, 38, 28 },
		hairStyle = "Bun",
		suitColor = { 46, 78, 84 }, -- Muted fitted teal-slate knit turtleneck
		shirtColor = { 46, 78, 84 },
		pantsColor = { 28, 34, 42 }, -- Dark knee-length skirt / slacks
		tieColor = nil,
		cardColor = { 236, 238, 240 }, -- Blank solid white keycard
		idlePose = "Work",
		expression = "Neutral",
		promptName = "Clara Vance",
	},
	npc_security_lobby = {
		gender = "Male",
		skin = { 228, 194, 166 },
		hairColor = { 62, 44, 32 },
		hairStyle = "Parted",
		suitColor = { 34, 42, 54 }, -- Plain dark navy tailored two-button suit
		shirtColor = { 242, 244, 246 }, -- Crisp white collared shirt
		pantsColor = { 28, 32, 38 }, -- Dark slacks
		tieColor = { 24, 30, 42 }, -- Narrow dark tie
		cardColor = { 236, 240, 244 }, -- Blank solid white keycard
		idlePose = "SternIdle",
		expression = "Stern",
		promptName = "Officer Rook",
	},
	security_enforcer = {
		gender = "Male",
		skin = { 98, 66, 48 }, -- Deep rich brown skin tone (Mr. Crane, Head of Floor Security)
		hairColor = { 20, 18, 18 }, -- Neat close-cropped black hair
		hairStyle = "CloseCrop",
		suitColor = { 24, 26, 30 }, -- Sharp dark charcoal/black tailored 2-button suit
		shirtColor = { 242, 244, 246 }, -- Crisp white collared shirt
		pantsColor = { 20, 22, 26 }, -- Dark slacks
		tieColor = { 18, 20, 24 }, -- Narrow dark tie
		cardColor = { 240, 242, 244 }, -- Blank solid white keycard
		idlePose = "SternIdle",
		expression = "Stern",
		promptName = "Mr. Crane",
	},
	npc_applicant_bg = {
		gender = "Male",
		skin = { 234, 200, 178 },
		hairColor = { 92, 64, 44 },
		hairStyle = "ShortParted",
		suitColor = { 52, 56, 62 }, -- Plain charcoal suit
		shirtColor = { 238, 240, 242 },
		pantsColor = { 32, 35, 40 },
		tieColor = { 36, 40, 48 },
		cardColor = { 176, 204, 224 }, -- Blank solid pale-blue keycard
		idlePose = "Idle",
		expression = "Anxious",
		promptName = "Toby Mercer",
	},
	npc_supervisor = {
		gender = "Male",
		skin = { 224, 198, 180 },
		hairColor = { 132, 138, 144 }, -- Neat parted silver-gray hair
		hairStyle = "SweptSilver",
		suitColor = { 26, 32, 40 }, -- Severe charcoal tailored suit
		shirtColor = { 242, 244, 246 },
		pantsColor = { 22, 26, 32 },
		tieColor = { 32, 40, 52 },
		cardColor = { 238, 240, 242 },
		idlePose = "SternIdle",
		expression = "Stern",
		promptName = "Director Thorne",
	},
	npc_researcher = {
		gender = "Female",
		skin = { 210, 172, 144 },
		hairColor = { 28, 28, 34 },
		hairStyle = "Bob",
		suitColor = { 226, 230, 228 }, -- Muted clinical coat/knit
		shirtColor = { 44, 72, 78 },
		pantsColor = { 30, 36, 42 },
		tieColor = nil,
		cardColor = { 166, 200, 224 },
		idlePose = "Work",
		expression = "Anxious",
		promptName = "Dr. Kestrel",
	},
	coworker_1 = {
		gender = "Female",
		skin = { 238, 210, 188 },
		hairColor = { 30, 26, 28 },
		hairStyle = "Shoulder",
		suitColor = { 48, 82, 86 }, -- Muted fitted teal knit
		shirtColor = { 48, 82, 86 },
		pantsColor = { 26, 32, 40 },
		tieColor = nil,
		cardColor = { 176, 204, 224 },
		idlePose = "Work",
		expression = "Neutral",
		promptName = "Elena Park",
	},
	coworker_2 = {
		gender = "Male",
		skin = { 150, 106, 78 },
		hairColor = { 26, 24, 24 },
		hairStyle = "ShortParted",
		suitColor = { 36, 46, 58 }, -- Dark navy suit
		shirtColor = { 240, 242, 244 },
		pantsColor = { 28, 32, 38 },
		tieColor = { 26, 34, 46 },
		cardColor = { 236, 240, 244 },
		idlePose = "Idle",
		expression = "Neutral",
		promptName = "Marcus Bell",
	},
	coworker_3 = {
		gender = "Female",
		skin = { 232, 204, 184 },
		hairColor = { 24, 26, 30 },
		hairStyle = "Bob",
		suitColor = { 54, 62, 70 }, -- Muted slate turtleneck
		shirtColor = { 54, 62, 70 },
		pantsColor = { 24, 28, 34 },
		tieColor = nil,
		cardColor = { 236, 240, 244 },
		idlePose = "Idle",
		expression = "Neutral",
		promptName = "Daria Sato",
	},
	bg_applicant_2 = {
		gender = "Female",
		skin = { 228, 198, 176 },
		hairColor = { 26, 26, 30 },
		hairStyle = "Shoulder",
		suitColor = { 62, 72, 74 },
		shirtColor = { 62, 72, 74 },
		pantsColor = { 30, 34, 40 },
		tieColor = nil,
		cardColor = { 176, 204, 224 },
		idlePose = "Sit",
		expression = "Anxious",
		promptName = "Mina Cho",
	},
	bg_archivist = {
		gender = "Male",
		skin = { 214, 182, 158 },
		hairColor = { 96, 84, 76 },
		hairStyle = "Parted",
		suitColor = { 44, 48, 56 },
		shirtColor = { 238, 240, 242 },
		pantsColor = { 30, 34, 40 },
		tieColor = { 32, 38, 46 },
		cardColor = { 236, 240, 244 },
		idlePose = "Work",
		expression = "Neutral",
		promptName = "Hollis Grant",
	},
} :: { [string]: CharacterAppearance }

return CharacterProfiles
