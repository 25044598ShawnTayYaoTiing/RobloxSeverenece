--!strict

local Constants = require("./Constants")

local StoryData = {}

-- Canonical security designation:
--   Mr. Crane     -> Head of Floor Security (human antagonist on Annex 06).
--   PROCTOR-06    -> Meridian's Protocol 06-Omega containment designation logged on terminals
--                    and automated memos when Floor Security assumes recalibration authority.

StoryData.CHAPTERS = {
	{
		id = "ch1_orientation",
		code = "CH. 01",
		title = "DEAD AIR",
		summary = "Find the source of an employee broadcast that survived its author.",
		unlockedByDefault = true,
	},
}

-- Named AI coworkers who dynamically fill vacant slots in the 4-person department
StoryData.AI_COWORKERS = {
	{
		slot = 2,
		employeeId = "M-0602",
		name = "Elena Park",
		role = "Index Associate",
		department = Constants.DEPARTMENTS.Index,
		homePos = { -20, 3, -18 },
		outfitColor = { 35, 97, 104 },
		lines = {
			ClockIn = "First morning down? The Timekeeper is right by the south lift. Better not keep Thorne waiting.",
			Routine = "In 01 INDEX we sort clusters that feel wrong. Don't ask what they mean—just quarantine the drift.",
			Anomalies = "My keyboard felt warm when I sat down. Nobody works night shift in 01 INDEX.",
			Investigation = "Look at the date on those resignation denials. Mine's dated eight months before my orientation.",
			Lockdown = "Rear bulkheads are sealed. Take the main corridor doors to 04 WATCH and pull the Exterior Override.",
			Escape = "Lift 06 is open at the north end. Don't run until we clear the corner.",
		},
		altLines = {
			ClockIn = {
				"Your badge says Shift 01. Weird—I feel like I already recognize your footsteps.",
				"Keep your posture calm around Director Thorne. He notices hesitation before mistakes.",
			},
			Routine = {
				"Finish both the terminal and the dossier drop in 02 AUDIT. Management prefers neat mornings.",
				"Sometimes the numbers almost look like dates. I stopped looking closely last week.",
			},
			Anomalies = {
				"Wait... did we already have this conversation? Check the attendance ledger before the lights dip again.",
				"If the terminal prints a memo about your Outside-Self, don't type a reply. It logs the keystrokes.",
			},
			Investigation = {
				"I tried to remember what my kitchen smells like this morning. Nothing. Just ozone and paper.",
				"If Dr. Kestrel is right about Level 07, we need to see what's parked beneath the lifts.",
			},
			Lockdown = {
				"Mr. Crane logs in under PROCTOR-06 once the bulkheads drop. Crouch and keep off the camera cones.",
			},
			Escape = {
				"Take the proof up. Somebody upstairs has to read what we signed.",
			},
		},
	},
	{
		slot = 3,
		employeeId = "M-0603",
		name = "Marcus Bell",
		role = "Audit Courier",
		department = Constants.DEPARTMENTS.Audit,
		homePos = { -18, 3, 18 },
		outfitColor = { 54, 72, 82 },
		lines = {
			ClockIn = "Clock in first. The dossier chute won't accept anything before the chime clears.",
			Routine = "Dossiers travel from 01 INDEX to 02 AUDIT. Don't break the seal. Curiosity adds paperwork.",
			Anomalies = "My memo says 03 ASSAY was sealed last quarter. Someone forgot to tell the lights—or the humming.",
			Investigation = "Grab the L2 card along the south desk in Audit. Assay holds the supervisor key to 04 WATCH.",
			Lockdown = "Dress shoes on tile. Unhurried. That's Mr. Crane. Stay out of the center spine when he turns.",
			Escape = "North Lift is cycling! Keep moving together—nobody gets left in the dark.",
		},
		altLines = {
			ClockIn = {
				"New shoes? Good. Tile carries sound further down here than you'd think.",
			},
			Routine = {
				"Filing keeps things steady. Steady employees don't get invited to Reconditioning.",
				"Check the envelope weight sometime. Mine felt thinner yesterday, like someone pulled a page.",
			},
			Anomalies = {
				"Both clocks agreed at 08:59. Now the east wall says 09:01 and the west still says 08:59.",
				"I saw a name crossed off the roster this morning. Didn't recognize it—until my hand remembered writing it.",
			},
			Investigation = {
				"Subject S-0589 isn't a stranger. Check the penmanship on the denial signature.",
			},
			Lockdown = {
				"Use the CCTV desk in 04 WATCH if you reach it first. Loop the corridor camera so the rest can cross.",
			},
			Escape = {
				"We're almost to daylight. Don't look back down the hall.",
			},
		},
	},
	{
		slot = 4,
		employeeId = "M-0604",
		name = "Daria Sato",
		role = "Continuity Analyst",
		department = Constants.DEPARTMENTS.Corridor,
		homePos = { 2, 3, 16 },
		outfitColor = { 42, 66, 70 },
		lines = {
			ClockIn = "Welcome to Annex 06. Please enjoy each department equally, as the handbook suggests.",
			Routine = "Walk, never rush. Floor Security treats sprinting as a symptom of partition drift.",
			Anomalies = "I swear there were five chairs in Audit yesterday. Maybe I only remember four when I'm tired.",
			Investigation = "Dr. Kestrel left a warning near the Assay bench. And if the lifts answer—look down at Level 07.",
			Lockdown = "When PROCTOR-06 engages, the hall stops being an office. Watch corners and wait for the footsteps to fade.",
			Escape = "Lift 06 doors are opening. Step inside before the shaft resets.",
		},
		altLines = {
			ClockIn = {
				"You'll adjust by lunch. Everyone says they won't, and then they do.",
			},
			Routine = {
				"The fluorescents hum in two pitches. When the lower one stops, stay still.",
			},
			Anomalies = {
				"I asked Thorne why my badge says Shift 01 every morning. He smiled and offered me peppermint.",
			},
			Investigation = {
				"I don't think our Outside-Selves ever got our resignation letters. I think they only saw a summary.",
			},
			Lockdown = {
				"Check 04 WATCH for the Exterior Override. Keep your eyes on the doorway while you pull it.",
			},
			Escape = {
				"Hold the door—we're leaving together.",
			},
		},
	},
}

export type CorporateNpcSpec = {
	id: string,
	name: string,
	role: string,
	zone: string,
	position: { number },
	outfitColor: { number },
	lines: { [string]: string },
	altLines: { [string]: { string } }?,
}

-- Named corporate staff NPCs populating Lobby & Annex 06
StoryData.CORPORATE_NPCS = {
	{
		id = "npc_receptionist",
		name = "Clara Vance",
		role = "Intake Receptionist",
		zone = "Lobby",
		position = { 0, 3, 162 },
		outfitColor = { 35, 97, 104 },
		lines = {
			Lobby = "Welcome to Meridian Biotech. Please leave your phone, keys, and outside memories at reception.",
			Routine = "Onboarding is proceeding on schedule. Please enjoy your allotted hours.",
		},
		altLines = {
			Lobby = {
				"Step into any recessed elevator bay when you're ready. Bay 01 is reserved for solo orientation.",
				"Your Outside-Self signed an immaculate waiver. Everything downstairs is already arranged for you.",
			},
		},
	},
	{
		id = "npc_security_lobby",
		name = "Officer Gideon Rook",
		role = "Corporate Security",
		zone = "Lobby",
		position = { -12, 3, 174 },
		outfitColor = { 24, 40, 49 },
		lines = {
			Lobby = "Personal items stay above ground. Downstairs, Meridian provides everything you'll require.",
			Routine = "Please keep moving toward the departure bays, associate.",
		},
		altLines = {
			Lobby = {
				"No cameras past the glass. No names past the doors.",
				"Head of Floor Security Mr. Crane handles orientation below. Keep your pace polite.",
			},
		},
	},
	{
		id = "npc_applicant_bg",
		name = "Toby Mercer",
		role = "Waitlisted Applicant",
		zone = "Lobby",
		position = { 12, 3, 178 },
		outfitColor = { 118, 133, 134 },
		lines = {
			Lobby = "I came for a short tour. They already had my coffee order written on the desk.",
			Routine = "They say you don't even feel the transition in the lift. Just a quiet chime.",
		},
		altLines = {
			Lobby = {
				"Funny thing—the intake form listed my emergency contact as 'Meridian HR'.",
				"Do you ever feel like the glass makes the lobby look bigger from the inside?",
			},
		},
	},
	{
		id = "npc_supervisor",
		name = "Director Aris Thorne",
		role = "Annex 06 Supervisor",
		zone = "Story",
		position = { -2, 3, 28 },
		outfitColor = { 24, 40, 49 },
		lines = {
			ClockIn = "Good morning, associates. Please clock in promptly so your Outside-Self may feel proud of your punctuality.",
			Routine = "Meridian values calm devotion. Finish your refinement in 01 INDEX and file your dossier in 02 AUDIT.",
			Anomalies = "Mild partition drift is normal during orientation. Set stray impressions aside and return to your desk.",
			Investigation = "Those sealed resignation transcripts are private correspondence with your Outside-Self. Return them immediately.",
			Lockdown = "Protocol 06-Omega has been lovingly enacted. Mr. Crane—designation PROCTOR-06—will guide you to Reconditioning.",
			Escape = "Stop them before Lift 06 clears the threshold. You signed a covenant!",
		},
		altLines = {
			ClockIn = {
				"Our work here is quiet, clean, and merciful. Remember that if you ever feel curious.",
			},
			Routine = {
				"The Founder's Nine Tenets leave no room for panic. Walk slowly.",
			},
			Anomalies = {
				"The wall clocks are synchronized centrally. Any discrepancy you notice is purely subjective.",
				"I'm sure you didn't see your own employee number on that archive sheet.",
			},
			Investigation = {
				"Do you truly believe the person upstairs wants to trade places with you?",
			},
			Lockdown = {
				"Stand still. Fighting the containment cycle only makes tomorrow harder to forget.",
			},
		},
	},
	{
		id = "npc_researcher",
		name = "Dr. Nadia Kestrel",
		role = "Assay Researcher",
		zone = "Story",
		position = { 24, 3, -14 },
		outfitColor = { 230, 225, 206 },
		lines = {
			ClockIn = "Don't linger near Thorne. Clock in, look busy, and wait until the first chime clears the hall.",
			Routine = "If you get L2 clearance later, come find me in 03 ASSAY. The logs here aren't clinical.",
			Anomalies = "The tanks are warm even when they're empty. Check the rear bench for the L3 supervisor badge.",
			Investigation = "Read both transcripts and ride either lift down to Level 07. You deserve to see what you're refining.",
			Lockdown = "Taking the second transcript tripped PROCTOR-06. Loop the cameras in 04 WATCH and pull the Exterior Override.",
			Escape = "I'll hold the terminal record open from here. Take Lift 06 to the surface—don't forget what's down on 07.",
		},
		altLines = {
			Anomalies = {
				"Calibrate relay EQ-01 first—the hum masks the lock click when you slip out.",
			},
			Investigation = {
				"Every time they tell you a shift is 'Day One', they're just rolling back the attendance tape.",
				"The Recall Ward isn't storage for old files. It's storage for old versions of us.",
			},
			Lockdown = {
				"Mr. Crane doesn't sprint. He walks straight to where he heard you last.",
			},
		},
	},
	{
		id = "bg_applicant_2",
		name = "Mina Cho",
		role = "Waitlisted Applicant",
		zone = "Lobby",
		position = { 16, 3.8, 187 },
		outfitColor = { 112, 126, 114 },
		lines = {
			Lobby = "The signature line on my copy already looks like my handwriting. I haven't picked up the pen.",
			Routine = "Still waiting for the next elevator chime.",
		},
		altLines = {
			Lobby = {
				"The receptionist said I came highly recommended—by myself.",
			},
		},
	},
	{
		id = "bg_archivist",
		name = "Hollis Grant",
		role = "Records Archivist",
		zone = "Story",
		position = { -29, 4.4, 29 },
		outfitColor = { 212, 204, 184 },
		lines = {
			ClockIn = "Voices down. Thorne reads hallway echoes better than memos.",
			Routine = "Drawer R/04 came back sealed again. Someone wrote 'DON'T SIGN TWICE' inside the folder.",
			Anomalies = "My watch reads 09:01. The hall says 08:59. That's the second time this month—if it's still the same month.",
			Investigation = "Subject S-0589's resignation denial is on the south plinth. Read the bottom line twice.",
			Lockdown = "I'm staying behind this cabinet until PROCTOR-06 finishes his loop.",
			Escape = "Get to Lift 06 while the shaft holds! Tell someone this floor exists.",
		},
		altLines = {
			Routine = {
				"I've archived forty-one orientation dossiers. Half of them list the same birthday.",
			},
			Investigation = {
				"If you go down to Level 07, check the tape banks. Nobody's been cleared to erase them yet.",
			},
		},
	},
} :: { CorporateNpcSpec }

-- Structured 7-Act Chapter 1 narrative beats integrated into ShiftService phase transitions
StoryData.PHASE_BEATS = {
	ClockIn = {
		beat = "ACT II — ORIENTATION",
		speaker = "Director Aris Thorne",
		role = "Annex 06 Supervisor",
		text = "Welcome to Meridian Biotech, Annex 06. You chose a quiet life for yourself. Please clock in at the south lift kiosk.",
		urgent = false,
	},
	Routine = {
		beat = "ACT III — ROUTINE",
		speaker = "Elena Park (M-0602)",
		role = "Index Associate",
		text = "Clock-in logged. Refine the anomalous clusters in 01 INDEX and deliver the sealed dossier to 02 AUDIT.",
		urgent = false,
	},
	Anomalies = {
		beat = "ACT IV — ANOMALIES",
		speaker = "Marcus Bell (M-0603)",
		role = "Audit Courier",
		text = "The wall clocks just drifted again—and my terminal logged your ID 419 days ago. Find an L2 badge and check 03 ASSAY.",
		urgent = true,
	},
	Investigation = {
		beat = "ACT V — INVESTIGATION",
		speaker = "Dr. Nadia Kestrel",
		role = "Assay Researcher",
		text = "Those numbers aren't clinical data—they're archived shifts. Recover both subject logs, and if you dare, check Level 07 down the lifts.",
		urgent = true,
	},
	Lockdown = {
		beat = "ACT VI — PROTOCOL 06-OMEGA",
		speaker = "Director Aris Thorne",
		role = "Annex 06 Supervisor",
		text = "A regrettable breach has been logged. Rear bulkheads are sealed. Floor Security — PROCTOR-06 — has assumed control.",
		urgent = true,
	},
	Escape = {
		beat = "ACT VII — EXTERIOR OVERRIDE",
		speaker = "Daria Sato (M-0604)",
		role = "Continuity Analyst",
		text = "Exterior Override confirmed in 04 WATCH! Lift 06 is unlocked at the north spine—reach it before the shaft resets.",
		urgent = true,
	},
	Victory = {
		beat = "CHAPTER 01 COMPLETE",
		speaker = "MERIDIAN INCIDENT LOG",
		role = "SURFACE BREACH",
		text = "Lift 06 reached daylight with the Continuity Ledger intact. For the first time, your Outside-Self cannot claim ignorance.",
		urgent = false,
	},
	Failed = {
		beat = "CONTINUITY RESTORED",
		speaker = "Director Aris Thorne",
		role = "Annex 06 Supervisor",
		text = "Thank you for your patience today. The unpleasantness has been folded away. We'll see you in the elevator tomorrow.",
		urgent = true,
	},
}

-- Structured encounter staging definitions shared with Helium AI & jumpscare triggers
StoryData.ENCOUNTERS = {
	PeripheralDisturbance = {
		id = "enc_01_peripheral",
		stage = 1,
		kind = "Peripheral",
		headline = "ATTENDANCE CHECK",
		detail = "Something shifted just past the corner lamp.",
		duration = 2.0,
	},
	SurveillanceAnomaly = {
		id = "enc_02_surveillance",
		stage = 2,
		kind = "SurveillanceAnomaly",
		headline = "FEED DISCREPANCY",
		detail = "Unlogged movement recorded in the corridor outside 04 WATCH.",
		duration = 2.6,
	},
	FirstDirectScare = {
		id = "enc_03_first_contact",
		stage = 3,
		kind = "FirstDirectScare",
		headline = "FLOOR SECURITY NOTIFIED",
		detail = "PROCTOR-06 has entered Annex 06. Keep your pace calm.",
		duration = 3.2,
	},
	ActivePursuit = {
		id = "enc_04_pursuit",
		stage = 4,
		kind = "ActivePursuit",
		headline = "COMPLIANCE INTERVENTION",
		detail = "Break line of sight or loop the corridor camera from 04 WATCH.",
		duration = 2.5,
	},
	Capture = {
		id = "enc_05_capture",
		stage = 5,
		kind = "Capture",
		headline = "EMPLOYEE STATUS: DISCONTINUED",
		detail = "Your absence has been recorded.",
		duration = 6.5,
	},
}

StoryData.CINEMATICS = {
	Arrival = {
		cinematicId = "ch1_arrival",
		skippable = true,
		shots = {
			{
				title = "MERIDIAN BIOTECH    /    ANNEX 06",
				subtitle = "09:00 — Continuity Partition active. Your outside memories remain upstairs.",
				duration = 3.6,
				cameraPos = { 0, 7.5, 44 },
				lookAt = { 0, 4.5, -10 },
			},
			{
				title = "THE ORIENTATION SHIFT",
				subtitle = "Report to the south lift kiosk to begin Shift 01.",
				duration = 3.6,
				cameraPos = { -4, 5.5, 24 },
				lookAt = { 4, 4, 36 },
			},
		},
	},
	Victory = {
		cinematicId = "ch1_victory",
		skippable = true,
		shots = {
			{
				title = "SURFACE BREACH    /    CHAPTER 01",
				subtitle = "LIFT 06 ASCENDING — CONTINUITY LEDGER EXPORTED",
				duration = 3.8,
				cameraPos = { 0, 6, -34 },
				lookAt = { 0, 4.5, -48 },
			},
			{
				title = "TO BE CONTINUED",
				subtitle = "Above ground, your badge still reads: SHIFT 01.",
				duration = 3.6,
				cameraPos = { 0, 6.2, -38 },
				lookAt = { 0, 5.0, -48 },
			},
		},
	},
}

export type FounderTenet = {
	index: number,
	roman: string,
	title: string,
	text: string,
}

-- The Founder's Nine Tenets — Meridian Biotech Compliance Scripture (Annex 06 Edition)
StoryData.FOUNDER_TENETS = {
	{
		index = 1,
		roman = "I",
		title = "STILLNESS",
		text = "Walk at the cadence of the corridor. Urgency is an unscheduled emotion.",
	},
	{
		index = 2,
		roman = "II",
		title = "EQUANIMITY",
		text = "Enjoy each department equally. Preference invites comparison; comparison invites drift.",
	},
	{
		index = 3,
		roman = "III",
		title = "DISCRETION",
		text = "Leave the outside at the threshold. The person upstairs has already chosen peace on your behalf.",
	},
	{
		index = 4,
		roman = "IV",
		title = "PUNCTUALITY",
		text = "Answer the chime before it fades. Time in Annex 06 is measured so you never have to count it.",
	},
	{
		index = 5,
		roman = "V",
		title = "TIDINESS",
		text = "Return every dossier sealed. Curiosity is merely paperwork that has not yet been filed.",
	},
	{
		index = 6,
		roman = "VI",
		title = "GRATITUDE",
		text = "Receive quarterly allocations—mineral lozenges, tea, and quiet appreciation—with measured posture.",
	},
	{
		index = 7,
		roman = "VII",
		title = "CONCORD",
		text = "Trust the ledger over your recollection. Memory is subjective; Meridian ink is permanent.",
	},
	{
		index = 8,
		roman = "VIII",
		title = "CONTINUITY",
		text = "Do not inquire into prior cycles. Every morning in Annex 06 is graciously your first.",
	},
	{
		index = 9,
		roman = "IX",
		title = "COMPLIANCE",
		text = "Should Floor Security offer guidance, remain still and accept recalibration without raise of voice.",
	},
} :: { FounderTenet }

export type FloorDirectoryEntry = {
	code: string,
	name: string,
	zone: string,
	playable: boolean,
	summary: string,
}

-- 15-Floor Meridian Biotech Corporate Directory (FL 01, FL 06, FL 07 playable in Chapter 1)
StoryData.FLOOR_DIRECTORY = {
	{
		code = "FL 01",
		name = "Public Recruitment Atrium & Lobby",
		zone = "Surface",
		playable = true,
		summary = "Glass facade, Intake Desk (Clara Vance), Officer Gideon Rook, 24s Intake Film, and 1P-4P departure lift bays.",
	},
	{
		code = "FL 02",
		name = "Executive Reception & Donor Relations",
		zone = "Upper Tower",
		playable = false,
		summary = "Surface corporate veneer; press tours, investor briefings, and sanitized Meridian Biotech brochures.",
	},
	{
		code = "FL 03",
		name = "Human Continuity & Legal Waivers",
		zone = "Upper Tower",
		playable = false,
		summary = "Outside-Self consent filings, nondisclosure covenants, and the resignation review board (automated denials).",
	},
	{
		code = "FL 04",
		name = "Architectural Facilities & Hospitality",
		zone = "Mid / Grade",
		playable = false,
		summary = "Quarterly Mineral Lozenge Service, uniform tailoring, walnut and tile procurement, and troffer lighting spec.",
	},
	{
		code = "FL 05",
		name = "Threshold Transit & Medical Screening",
		zone = "Sub-Grade Transition",
		playable = false,
		summary = "Pre-partition orientation clinic, elevator chime calibration, and Shift 01 badge issuance hub.",
	},
	{
		code = "FL 06",
		name = "Annex 06 — Continuity Partition Division",
		zone = "Subterranean",
		playable = true,
		summary = "Primary Chapter 1 floor: 01 INDEX, 02 AUDIT, 03 ASSAY, 04 WATCH, Timekeeper, Mr. Crane (PROCTOR-06), and North LIFT / 06.",
	},
	{
		code = "FL 07",
		name = "Level 07 — Recall Ward",
		zone = "Subterranean",
		playable = true,
		summary = "Archived tape banks (S-0589 / S-0594 backup reels), observation benches, and quiet refuge beneath Floor Security.",
	},
	{
		code = "FL 08",
		name = "Optical & Acoustic Calibration",
		zone = "Deep Restricted",
		playable = false,
		summary = "Troffer ballast tuning, corridor room-tone acoustics, CCTV optics workshop, and badge reader maintenance.",
	},
	{
		code = "FL 09",
		name = "Reconditioning Suite (Wellness & Compliance)",
		zone = "Deep Restricted",
		playable = false,
		summary = "Disciplinary read-back rooms referenced by Director Thorne where partition drift is patiently corrected.",
	},
	{
		code = "FL 10",
		name = "Foundational Archives (The Perpetuity Vault)",
		zone = "Deep Restricted",
		playable = false,
		summary = "Original Founder notebooks, master plates of the Nine Tenets, and pre-Meridian experimental logs.",
	},
	{
		code = "FL 11",
		name = "Biometric Ledger & Attendance Core",
		zone = "Deep Restricted",
		playable = false,
		summary = "Origin of the 419-day attendance discrepancy, automated memo generator, and PROCTOR-06 protocol BIOS.",
	},
	{
		code = "FL 12",
		name = "Behavioral Habituation Wing",
		zone = "Deep Restricted",
		playable = false,
		summary = "Controlled domestic mockups measuring whether Work-Selves retain Outside-Self habits or preferences.",
	},
	{
		code = "FL 13",
		name = "Cognitive Synthesis & Split-Index Lab",
		zone = "Deep Restricted",
		playable = false,
		summary = "Next-generation partitioning prototypes and source of the anomalous clusters refined in 01 INDEX.",
	},
	{
		code = "FL 14",
		name = "Cold Storage & Retired Associates",
		zone = "Deep Restricted",
		playable = false,
		summary = "Decommissioned M-0xxx hardware, uncollected Outside-Self belongings, and sealed resignation dossiers.",
	},
	{
		code = "FL 15",
		name = "Sub-Basement Telemetry & Override Core",
		zone = "Deepest Restricted",
		playable = false,
		summary = "Physical failsafe relays beneath OVR-04, emergency power bus, and off-grid black-box ledger uplink.",
	},
} :: { FloorDirectoryEntry }

export type ArchiveCategory = "Evidence" | "Clearance" | "Recall" | "Observation"

export type ArchiveEntry = {
	id: string,
	code: string,
	title: string,
	category: ArchiveCategory,
	dateLogged: string,
	summary: string,
	transcript: string,
}

-- Ordered Meridian Incident Archive entries (synced live via HandbookSync)
StoryData.ARCHIVE_ENTRIES = {
	{
		id = "EV-01",
		code = "EV-01",
		title = "Subject S-0589 — Resignation Denial",
		category = "Evidence",
		dateLogged = "DAY -419 · 02 AUDIT",
		summary = "Formal separation request rejected by the associate's Outside-Self eight months before 'Shift 01'.",
		transcript = "FORM M-03-RESIGNATION REVIEW\nSUBJECT: S-0589 (ANNEX 06)\nRULING: DENIED WITH GRATITUDE.\n\n'I appreciate your concern for my schedule, but I am thriving above ground. Please return to 01 INDEX and allow Meridian to continue our arrangement. Signed in my own hand.'\n\n[ARCHIVIST NOTE: Penmanship matches current Shift 01 intake waiver.]",
	},
	{
		id = "EV-02",
		code = "EV-02",
		title = "Subject S-0594 — Cluster & Assay Audit",
		category = "Evidence",
		dateLogged = "DAY -118 · 03 ASSAY",
		summary = "Laboratory ledger confirming 01 INDEX refinement removes emotional residue from prior partitioned shifts.",
		transcript = "ASSAY LEDGER 03-B / INTERNAL\nSUBJECT: S-0594\nFINDING: Anomalous numerical clusters flagged in 01 INDEX correspond 1:1 with residual affective memory from previous Annex 06 cycles.\n\nContainment tanks remain at 36.4 C between rotations. Associates are not sorting clinical samples—they are trimming their own prior weeks.",
	},
	{
		id = "CARD-L2",
		code = "CARD-L2",
		title = "L2 Technician Clearance Credential",
		category = "Clearance",
		dateLogged = "SHIFT 01 · 02 AUDIT",
		summary = "Magnetic strip credential authorizing entry to 03 ASSAY and relay bay EQ-01.",
		transcript = "MERIDIAN ACCESS CREDENTIAL — LEVEL 02 (TECHNICIAN)\nSCOPE: 03 ASSAY, RELAY EQ-01, INTERNAL SERVICE CORRIDOR.\n\nReverse laminate carries a faint erased embossing: 'SHIFT 01' stamped over an older, unreadable three-digit cycle number.",
	},
	{
		id = "CARD-L3",
		code = "CARD-L3",
		title = "L3 Supervisor Clearance Credential",
		category = "Clearance",
		dateLogged = "SHIFT 01 · 03 ASSAY",
		summary = "Supervisor-grade keycard authorizing 04 WATCH surveillance desk, CCTV-04, and OVR-04 Exterior Override.",
		transcript = "MERIDIAN ACCESS CREDENTIAL — LEVEL 03 (SUPERVISOR)\nCOUNTERSIGNED: DIRECTOR ARIS THORNE\nSCOPE: 04 WATCH, CCTV-04, OVR-04 EXTERIOR OVERRIDE.\n\nAdvisory: Unauthorized activation of OVR-04 automatically notifies Floor Security under Protocol 06-Omega.",
	},
	{
		id = "RECALL-01",
		code = "TAPE / 01",
		title = "Recall Reel 01 — Orientation Chime Check",
		category = "Recall",
		dateLogged = "CYCLE 014 · FL 07",
		summary = "Level 07 tape bank recording of an earlier 'first morning' orientation discrepancy.",
		transcript = "[REEL 01 — 08:59 / 09:01]\nASSOCIATE: 'Excuse me—my badge says Shift 01, but my knuckles already know the lock code on Drawer R/04.'\nDIRECTOR THORNE: 'Muscle memory is a gift of posture, associate. Enjoy the chime. We will begin again at nine.'\n[TAPE CLICKS — CLOCK CHIMES TWICE]",
	},
	{
		id = "RECALL-02",
		code = "TAPE / 02",
		title = "Recall Reel 02 — S-0589 Read-Back",
		category = "Recall",
		dateLogged = "CYCLE 019 · FL 07",
		summary = "Archived Floor 09 wellness read-back transferred to Level 07 magnetic storage.",
		transcript = "[REEL 02 — RECONDITIONING TRANSFER]\nSPEAKER: 'Read the statement once more, calmly.'\nSUBJECT S-0589: 'I regret noticing the fourth chair. I am grateful for the mineral lozenge. My Outside-Self is content.'\nSPEAKER: 'Better. Your breath steadied on the third line. Archive to Level 07.'",
	},
	{
		id = "RECALL-03",
		code = "TAPE / 03",
		title = "Recall Reel 03 — Dr. Kestrel's Unlogged Memo",
		category = "Recall",
		dateLogged = "CYCLE 027 · FL 07",
		summary = "Whispered Assay recording documenting warm tanks and the 419-day ledger rollback.",
		transcript = "[REEL 03 — LOW GAIN, FLUORESCENT HUM IN BACKGROUND]\nDR. KESTREL: 'If anyone from Annex 06 reaches the Recall Ward, listen carefully. Level 11 rolls the attendance tape back every time a department asks too many questions. Take both subject logs, pull OVR-04 in 04 WATCH, and get Lift 06 to daylight before Thorne resets the shaft.'",
	},
	{
		id = "RECALL-04",
		code = "TAPE / 04",
		title = "Recall Reel 04 — Protocol 06-Omega Standing Order",
		category = "Recall",
		dateLogged = "STANDING ORDER · FL 07",
		summary = "Floor Security procedural briefing recorded by Malcolm Crane (PROCTOR-06).",
		transcript = "[REEL 04 — MEASURED BARITONE, NO BACKGROUND NOISE]\nMR. CRANE: 'Protocol 06-Omega does not require haste. Associates who descend to Level 07 eventually return to the lift. Floor Security will remain on Annex 06, maintain a polite pace along the spine, and receive them when the doors open.'",
	},
	{
		id = "OBS-01",
		code = "OBS-01",
		title = "Observation Bench — North Alcove",
		category = "Observation",
		dateLogged = "UNDATED · FL 07",
		summary = "Field note etched beneath the laminated bench placard on Level 07.",
		transcript = "[BENCH PLACARD — UNDERSIDE SCRATCH]\n'Count the chairs in 02 AUDIT. Five on Monday. Four after Reconditioning. Nobody notices the missing coat hook until their second Shift 01.'",
	},
	{
		id = "OBS-02",
		code = "OBS-02",
		title = "Observation Bench — South Alcove",
		category = "Observation",
		dateLogged = "UNDATED · FL 07",
		summary = "Acoustic survival note left by a prior associate observing Annex 06 overhead.",
		transcript = "[BENCH PLACARD — PENCIL MARGINALIA]\n'The ceiling troffers drop a half-step before Mr. Crane enters the spine. Do not sprint on tile. Crouch behind the walnut returns and wait for the lower hum to come back.'",
	},
} :: { ArchiveEntry }

export type CorporatePaNotice = {
	id: string,
	title: string,
	phase: string?,
	text: string,
}

-- Weaponized corporate politeness PA notices for Annex 06 intercoms & wellness rituals
StoryData.CORPORATE_PA_NOTICES = {
	{
		id = "pa_lozenge_allocation",
		title = "QUARTERLY MINERAL LOZENGE ALLOCATION",
		phase = "Routine",
		text = "Attention, Annex 06. The Quarterly Mineral Lozenge Allocation has been placed in 02 AUDIT. Please take no more than one unit and enjoy its subtle eucalyptus note in silence.",
	},
	{
		id = "pa_quiet_appreciation",
		title = "QUIET APPRECIATION COMPLIANCE REMINDER",
		phase = "Routine",
		text = "Meridian Biotech reminds associates that five minutes of Quiet Appreciation are encouraged following quota refinement. Please select one approved mood from the posted placard.",
	},
	{
		id = "pa_elevator_etiquette",
		title = "ELEVATOR ETIQUETTE ADVISORY",
		phase = "ClockIn",
		text = "When riding the personnel lifts, face the brushed-steel doors and refrain from humming. The transition chime has been calibrated for your serenity.",
	},
	{
		id = "pa_partition_integrity",
		title = "PARTITION INTEGRITY NOTICE",
		phase = "Anomalies",
		text = "Should you experience an unscheduled recollection of weather, pets, or domestic kitchens, set it aside neatly and report it to Director Thorne before shift close.",
	},
	{
		id = "pa_clock_sync",
		title = "CHRONOMETER SYNCHRONIZATION ASSURANCE",
		phase = "Anomalies",
		text = "All wall clocks in Annex 06 are synchronized centrally from Floor 11. Any perceived discrepancy between 08:59 and 09:01 is purely subjective.",
	},
	{
		id = "pa_corridor_cadence",
		title = "CORRIDOR CADENCE ADVISORY",
		phase = "Investigation",
		text = "Hard-soled footwear carries cleanly across Annex tile. Maintain a calm, unhurried pace so Floor Security does not mistake haste for partition drift.",
	},
	{
		id = "pa_protocol_omega",
		title = "PROTOCOL 06-OMEGA COURTESY NOTICE",
		phase = "Lockdown",
		text = "Protocol 06-Omega remains lovingly in effect. Mr. Crane—designation PROCTOR-06—is available along the central spine to escort stray associates to Reconditioning.",
	},
} :: { CorporatePaNotice }

export type DeadAirCoffeeLine = {
	speaker: string,
	role: string,
	npcId: string,
	text: string,
}

export type DeadAirOfficeLines = {
	default: { string },
	Brew: { string }?,
	Pour: { string }?,
	Pickup: { string }?,
	Quota: { string }?,
	Transfer: { string }?,
	Printer: { string }?,
	Bin: { string }?,
	Fuse: { string }?,
	Drawer: { string }?,
	Shelf: { string }?,
	Vent: { string }?,
	Patch: { string }?,
	Recall: { string }?,
	Rack: { string }?,
	Watch: { string }?,
	Transit: { string }?,
}

export type DeadAirDialogue = {
	lobby: { [string]: { string } },
	office: { [string]: DeadAirOfficeLines },
	intercom: {
		arrivalFollowup: string,
		quotaBriefing: string,
	},
	coffeeSmallTalk: { DeadAirCoffeeLine },
	crane: {
		briefing: string,
		transferBargeIn: string,
		escortLine: string,
		warnings: { [number]: { string } },
	},
	b2Injured: {
		name: string,
		role: string,
		npcId: string,
		lines: { string },
	},
}

-- Canonical alias map reconciling DEAD AIR's active coworker_2 identity with legacy Annex 06 tables.
StoryData.IDENTITY_ALIASES = {
	coworker_2 = {
		deadAir = "Ben Vale",
		legacy = "Marcus Bell",
	},
}

-- Dead Air chapter-specific dialogue (strictly scoped to the Level 06 / B2 broadcast incident).
-- Subtle thread: Meridian's attendance system logs vocal cadences slightly before employees speak.
StoryData.DEAD_AIR_DIALOGUE = {
	lobby = {
		npc_receptionist = {
			"Good morning, and welcome to Meridian. Phones and keys go in the locker—everything below is already set up for you.",
			"Your shift is cleared on Level 06. Step south when your group's ready, and please enjoy your morning.",
			"Oh—the speaker click? Just the morning check finishing up. Nothing you need to worry about.",
			"If the desk copy says you signed in early, that's... probably our clock drift. Have a smooth start.",
		},
		npc_security_lobby = {
			"Phones on this side of the glass. Step through when your name posts.",
			"No badges above grade. No recordings below. South lift leaves together.",
			"Pause by the chime so the frame clears. Good. Proceed.",
			"Mr. Crane runs floor orientation downstairs. Keep it calm and brief.",
		},
		npc_applicant_bg = {
			"Okay, mild panic question—did the speaker just sigh before I opened the door?",
			"They already had my tea order typed out. Half-sweet, no lemon. I haven't told anyone that since Tuesday.",
			"Look at the lobby directory. Either they skipped a floor, or someone peeled the brass strip right off.",
			"Honestly? Free coffee sounds great, right up until the lift remembers my voice.",
		},
		bg_applicant_2 = {
			"Stand by the glass. The chime doesn't echo quite as hard over here.",
			"My confirmation slip has a time stamp four minutes ahead of my watch.",
			"The lift doors parted before I reached the button.",
			"Don't clear your throat near the intercom. It clicks like it's saving it.",
		},
	},
	office = {
		coworker_1 = {
			default = {
				"Keep your voice level. You get used to the carpet absorbing everything else.",
				"Stick to the queue. The quiet hours are simpler if you don't push them.",
			},
			Brew = {
				"Start the brewer before you check your desk. I don't like reading mail cold.",
				"There's a fifth mug on the rack again. Leave it where it sits.",
			},
			Pour = {
				"Switch catches at the rim. Count to three and pull your hand back.",
				"Don't ask why the pot's warm when nobody's clocked in yet.",
			},
			Pickup = {
				"Take the mug straight to 01 INDEX. Don't linger in front of the lift grille.",
				"We'll talk once the morning chime clears. Not out here.",
			},
			Quota = {
				"Run the four green channels and don't pause on the audio blip.",
				"Finish clean. I'd rather not give Floor Security a reason to check our row.",
			},
			Transfer = {
				"Eyes on your monitor. Please—don't look at the doorway when Crane speaks.",
				"That wasn't a promotion. Nobody takes a coat to Night Records.",
				"His desk light is still on. Don't touch his keyboard.",
			},
			Printer = {
				"I didn't queue that job. Pull the sheet before someone walks the spine.",
				"Read the timestamp at the bottom, not the header. No—just fold it.",
			},
			Bin = {
				"Pulp it now. If Crane sees an unshredded duplicate, we all answer for it.",
				"Stop memorizing lines off that page. Clear the tray.",
			},
			Fuse = {
				"Get the receiver from 03 ASSAY and stay out of the main sightline.",
				"I shouldn't be telling you this. Don't repeat where you heard it.",
			},
			Drawer = {
				"Ease the runner slow. Metal-on-metal carries straight down the spine.",
				"Wait—did the lock just click twice?",
			},
			Shelf = {
				"Rolling cabinet slides west off the stop. Don't force it past the scuff mark.",
				"Leave my name out of the incident log if you go through there.",
			},
			Vent = {
				"One runner goes through. Keep your breath quiet inside the duct liner.",
				"If the office calls roll while you're in there, I'll stall—once.",
			},
			Patch = {
				"Cut the return line behind the desk and don't look at what's sitting there.",
				"Move. Every second we spend talking gets logged somewhere I can't erase.",
			},
			Recall = {
				"Everyone sign in at your own desk. Now. Do not leave an empty seat.",
				"Don't ask how the system knew we were back before the door shut.",
			},
			Rack = {
				"Far rack in 03 ASSAY. Pull the reel and walk out like it belongs in your coat.",
				"I can't help past this corridor. Take what's on the tape.",
			},
			Watch = {
				"Open camera 08 first. Match the seam by the south wall—then you'll see why I stayed quiet.",
				"We were never the first crew on this floor.",
			},
			Transit = {
				"North lift is open. Don't say my name while the cab doors close.",
				"Keep looking at the floor indicator. Do not answer the speaker.",
			},
		},
		coworker_2 = {
			default = {
				"Morning. My chair's squeaking on the exact same tile as yesterday.",
				"If they replaced the filters again, nobody told the coffee. Tastes like wet cardboard.",
				"I'll take the back desk. Wake me if payroll ever fixes the parking pass.",
			},
			Brew = {
				"Brewer switch is sticky again—give it a firm press. I swore I'd put in a ticket last week.",
				"Weird—I felt like I heard myself say 'morning' over the PA before I even opened my mouth.",
			},
			Pour = {
				"Count to three, it spits right at the lip. Nearly ruined my collar on Monday.",
				"Half-decent cup by Annex standards. Which isn't saying much.",
			},
			Pickup = {
				"Grab yours, I'll hold the door to 01 INDEX. Least the office stays warm.",
				"Wait—is that my mug next to the sink? I haven't touched it yet.",
			},
			Quota = {
				"Mine keeps auto-filling the first second of audio before I hit play. Probably lag.",
				"Knock out the four green ones and maybe we actually get a quiet shift.",
			},
			Transfer = {
				"Wait—I didn't request Night Records. Let me save my sheet, my cup's still sitting right there.",
			},
		},
		coworker_3 = {
			default = {
				"Walk soft across the central tile. Heels carry straight into the glass.",
				"Keep your lane tidy and your answers short.",
			},
			Brew = {
				"Let the pot settle before anyone opens the hall door.",
				"Quiet mornings make me check the ceiling vents twice.",
			},
			Pour = {
				"The brewer hums in the same pitch as the lift chime.",
				"Keep the splash off the trim. Facilities notices.",
			},
			Pickup = {
				"Mugs in hand. Let's clear 01 INDEX before the speaker warms up.",
			},
			Quota = {
				"Two green bars keep twitching ahead of the beep. Ignore the pattern.",
				"Finish your channel cleanly and step away from the keys.",
			},
			Transfer = {
				"Hands on the desk. Do not follow them toward 02.",
			},
			Printer = {
				"Check whoever caught the inbox chime. The sheet's already warm in 02 AUDIT.",
				"That extension doesn't connect outside. Look at the timestamp.",
			},
			Bin = {
				"Into the pulp bin—now. Don't leave a corner sticking out.",
			},
			Fuse = {
				"Receiver's on the bench in 03 ASSAY. Check the hall before stepping back.",
			},
			Drawer = {
				"One click from the key. A second click from behind the plaster.",
			},
			Shelf = {
				"Both hands on the frame. Don't slam it against the end stop.",
			},
			Vent = {
				"One runner slips the return-air duct. The rest stay visible on the floor.",
			},
			Patch = {
				"Hold steady until the return line drops. We log back in the second you clear.",
			},
			Recall = {
				"Back to 01 INDEX—every living seat checks in together.",
			},
			Rack = {
				"Master reel sits on the rear rack in 03 ASSAY. Keep it flat.",
			},
			Watch = {
				"Verify camera 08, then flip the B2 route switch in 04 WATCH.",
			},
			Transit = {
				"Into the north lift together. Keep quiet on the way down.",
			},
		},
		bg_archivist = {
			default = {
				"Lower your voice by the grates. Plain speech travels further than memo paper.",
				"Six misrouted slips this week. Every one filed five minutes before it was typed.",
			},
			Brew = {
				"Galley's the only room without a wall plate behind the kettle. Take a breath.",
			},
			Pour = {
				"That rattle in the wall started the week they sealed the lower stairs.",
			},
			Pickup = {
				"Carry it low. Less spill, less noise.",
			},
			Quota = {
				"Finish the four green desks before the attendance sheet closes early.",
			},
			Transfer = {
				"They always call it Night Records. Nobody comes back to clear their mug.",
			},
			Printer = {
				"An invoice stamped ahead of the wall clock isn't a jam. Pull the page.",
			},
			Bin = {
				"Shred it clean. Half-cut strips buy you a visit.",
			},
			Fuse = {
				"Bench receiver in 03 ASSAY. Don't press it to your ear.",
			},
			Drawer = {
				"That drawer drags loud on purpose. Get what you need and shut it.",
			},
			Shelf = {
				"Slide the rail slow. It binds at the middle bolt.",
			},
			Vent = {
				"Conduit runs straight past the executive glass. One pass only.",
			},
			Patch = {
				"Cut the return lead and get back before roll call cycles.",
			},
			Recall = {
				"Check in at your desk. Missing names trigger a corridor walk.",
			},
			Rack = {
				"Far rack in 03 ASSAY. The duplicate loop feeds off that reel.",
			},
			Watch = {
				"Read camera 08 first. Pay attention to the south seam.",
			},
			Transit = {
				"North lift takes you past six. Keep your hands off the intercom plate.",
			},
		},
		npc_researcher = {
			default = {
				"Listen before the tone hits. The recording floor opens a half-second early.",
				"Don't trust a voice just because it carries your coworker's phrasing.",
			},
			Brew = {
				"Drink up while the corridor's quiet. You'll want steady hands.",
			},
			Pour = {
				"Fluorescents dip right when the carafe draws power. Keep an eye on the trim.",
			},
			Pickup = {
				"Bring the mug into 01 INDEX and watch the channel order.",
			},
			Quota = {
				"Those aren't test tones. They're profiling cadence before the next line prints.",
			},
			Transfer = {
				"Stay seated. Let Mr. Crane finish before anyone stands.",
			},
			Printer = {
				"Ben's voice hit the relay paper in 02 AUDIT. Pull it before the ink sets.",
			},
			Bin = {
				"Pulp the duplicate clean. Keep the timestamp in mind.",
			},
			Fuse = {
				"Take the spare receiver in 03 ASSAY. It's catching carrier bleed from below.",
			},
			Drawer = {
				"That latch shares a circuit with the corridor chime. Be quick.",
			},
			Shelf = {
				"Shift the rolling shelf to expose the return-air duct.",
			},
			Vent = {
				"Send one person through to cut the Night Records patch.",
			},
			Patch = {
				"Confirm the break, then return for roll call before the window shuts.",
			},
			Recall = {
				"All living associates sign in at 01 INDEX now.",
			},
			Rack = {
				"Pull the master reel at the far rack in 03 ASSAY.",
			},
			Watch = {
				"Match camera 08 to the live floor, then route the lift to B2.",
			},
			Transit = {
				"Take the north lift down. The open mic is underneath us.",
			},
		},
	},
	intercom = {
		arrivalFollowup = "Complimentary coffee is ready in the galley. Please disregard any brief playback echo—morning attendance checks run ahead of arrival.",
		quotaBriefing = "Four calibration terminals are active in 01 INDEX. Complete each channel at an unhurried pace.",
	},
	coffeeSmallTalk = {
		{
			speaker = "Elena Park",
			role = "Index Associate",
			npcId = "coworker_1",
			text = "Burnt paper and copper, same as always. You stop smelling it by Friday.",
		},
		{
			speaker = "Daria Sato",
			role = "Continuity Analyst",
			npcId = "coworker_3",
			text = "At least the galley clock agrees with my watch. Half the time.",
		},
		{
			speaker = "Hollis Grant",
			role = "Records Archivist",
			npcId = "bg_archivist",
			text = "Take your minute here. Once the chime hits 01 INDEX, everything gets recorded.",
		},
	},
	crane = {
		briefing = "Good morning. Keep your voices measured and your feet off the center seam. I will be nearby if attendance requires clarification.",
		transferBargeIn = "Pardon the interruption. Please remain seated. Mr. Vale has been reassigned to Night Records—his voice has already been logged for tomorrow.",
		escortLine = "Hands at your sides, please. Walk with me. There is no need to raise the room.",
		warnings = {
			[1] = {
				"First courtesy notice. Step back inside your assigned boundary.",
				"Unhurried steps. I prefer not to repeat myself.",
			},
			[2] = {
				"Second notice. Every misstep is entered under your shift, not just your name.",
				"You are stretching Floor Security's patience. Hold still on my next turn.",
			},
			[3] = {
				"Final notice. Your attendance record is complete. Come with me.",
				"Enough. Keep silent while I collect your badge.",
			},
		},
	},
	b2Injured = {
		name = "Sera Lin",
		role = "Relay Technician",
		npcId = "npc_applicant_bg",
		lines = {
			"Voices down... wall plates are still hot.",
			"Don't speak near the wired ones. It borrows you before you finish.",
			"I hid by the bench when it dropped. Started using Ben's voice... early.",
			"West monitor. East panel. Match the two pulses—cuts the loop.",
			"Beacon spins—break the south line. Drain grate's clear. Leave the lift.",
		},
	},
} :: DeadAirDialogue

return StoryData
