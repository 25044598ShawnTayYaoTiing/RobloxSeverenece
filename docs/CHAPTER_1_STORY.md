# AFTERSHIFT — Chapter 1 Story Bible: *The Orientation Shift*

> **Target First-Playthrough Duration:** 20–30 minutes (`SHIFT_DURATION_SECONDS = 1500` / 25 min timer once Clock-In completes)  
> **Primary Inspiration:** *Severance* (corporate surrealism, memory partitioning, quiet institutional dread)  
> **Secondary Influences:** *The Stanley Parable*, *Control*, *SOMA*, *Alien: Isolation*, Roblox *DOORS*

---

## 1. Core Premise & Canonical Lore

**Meridian Biotech** operates an underground biotechnology division inside **Annex 06 (Continuity Partition Division)**. Employees undergo **Continuity Partitioning**: their *Outside-Self* lives freely above ground while their *Work-Self* exists strictly between elevator chimes.

Initially, Annex 06 presents itself as quiet, generous, and orderly—warm walnut panels, teal office carpet, polite handbooks (*"The Founder's Nine Tenets"*), and reassuring supervisors. The horror emerges gradually through small inconsistencies: attendance dates logged 419 days before "Shift 01", clocks drifting between `08:59` and `09:01`, warm empty containment tanks, resignation denials signed in the employee's own handwriting, and the subterranean **Level 07 — Recall Ward** beneath the personnel lifts.

### Resolved Security Designation (Mr. Crane vs. `PROCTOR-06`)
- **Mr. Crane** — The human **Head of Floor Security** on Annex 06 (grounded R6 Black man, dark charcoal 2-button suit, close-cropped hair, blank white lanyard, deep calm voice). He never runs blindly; he walks steadily, listens for noise, and speaks with unsettling corporate courtesy.
- **`PROCTOR-06` ("The Proctor")** — Meridian's official **Protocol 06-Omega** containment designation logged on terminals, automated memos, and incident reports when Mr. Crane assumes recalibration authority during Anomalies through Escape.

---

## 2. Seven-Act Progression

| Act | Game Phase | Target Pace | Narrative Purpose | Key Player Actions |
| --- | --- | --- | --- | --- |
| **Act I** | `Lobby` (Recruitment) | 2–4 min | Establish Meridian as a credible, calm workplace without spoiling the horror. | Watch/skip the 24 s Intake Film (subtle `419 days ago` ledger discrepancy), talk to atrium staff, enter `1P`–`4P` elevator bay. |
| **Act II** | `ClockIn` (Orientation) | 3–5 min | Arrive at Annex 06; learn interaction rhythm through real workplace tasks. | Arrival cinematic → Director Thorne's welcome speech (delivered after watch/skip) → clock in at South Lift Timekeeper. |
| **Act III** | `Routine` | 5–8 min | Establish normal departmental routine with faintly unsettling undertones. | Complete **both** core L1 duties: refine anomalous clusters on `TERM-01` (`01 INDEX`) and deliver sealed dossier `DOC-01` to `DROP-01` (`02 AUDIT`). |
| **Act IV** | `Anomalies` | 4–5 min | Crack the facade: drifting clocks, contradictory memos, warm empty tanks, Encounter 1 & 2. | Recover `CARD-L2`, enter `03 ASSAY`, calibrate `EQ-01` relay, inspect `MACH-01` containment unit. |
| **Act V** | `Investigation` | 4–5 min | Connect Meridian's data to the employees' own partitioned histories; discover Level 07. | Collect `EV-01` (`S-0589`, Audit) and `EV-02` (`S-0594`, Assay), grab `CARD-L3`, ride lift down to **Level 07 — Recall Ward** (optional narrative beat + `EncounterCue`). |
| **Act VI** | `Lockdown` | 3–4 min | Protocol 06-Omega seals rear `-R` bulkheads; Annex 06 turns hostile; Encounter 3 & 4. | Evade **Mr. Crane (`PROCTOR-06`)**, optionally operate `04 WATCH` CCTV console (`CCTV-04`) to track/loop cameras, pull `OVR-04` Exterior Override (co-op scaled). |
| **Act VII** | `Escape` → `Victory` / `Failed` | 2–3 min | Final pursuit to daylight with the Continuity Ledger, or polite erasure. | Survive final chase to North `LIFT / 06`. **Victory:** Surface Breach cinematic teasing *Shift 01* above ground. **Failure:** *EMPLOYEE STATUS: DISCONTINUED* / *Continuity Restored*. |

---

## 3. Character Relationships, Motivations & Speaking Style

All 10 speaking NPCs/coworkers now support **multi-line non-repeating rotation** (`lines` + `altLines` in [StoryData.luau](file:///C:/RobloxProjects/.local/worktree-integrated/src/shared/StoryData.luau)):

| Character | Role | Personal Motivation | Knowledge Level | Voice / Tone |
| --- | --- | --- | --- | --- |
| **Clara Vance** | Intake Receptionist (Atrium) | Keep departures serene and waivers spotless. | Surface-level procedure; avoids naming Annex 06 secrets. | Warm, crisp, rehearsed (`voiceId "4"`). |
| **Officer Gideon Rook** | Lobby Security (Atrium) | Enforce the glass threshold ("no names past the doors"). | Knows Mr. Crane runs Annex 06 below. | Slow, low, deadpan (`voiceId "3"`). |
| **Toby Mercer** | Waitlisted Applicant (Atrium) | Nervous curiosity—noticed Meridian knew his coffee order. | Outsider noticing small cracks. | Quick, slightly uneasy (`voiceId "5"`). |
| **Mina Cho** | Waitlisted Applicant (Atrium) | Quiet dread—her copy already looked signed. | Outsider noticing signature anomaly. | Quiet, hesitant (`voiceId "6"`). |
| **Director Aris Thorne** | Annex 06 Supervisor | Preserve departmental harmony and protect the Covenant. | Full knowledge of denied resignations & `PROCTOR-06`. | Polished, paternal, chilling (`voiceId "1"`). |
| **Dr. Nadia Kestrel** | Assay Researcher | Quietly guide associates to uncover Level 07 and escape. | Knows the numbers are archived shifts & what lies on Level 07. | Sharp, whispered, urgent (`voiceId "2"`). |
| **Hollis Grant** | Records Archivist (`02 AUDIT`) | Survive quietly behind filing cabinets; tracks clock drift. | Suspects repeated orientation cycles & birthdays. | Dry, weary (`voiceId "7"`). |
| **Elena Park (`M-0602`)** | AI Coworker — Index | Notice small sensory clues while staying compliant. | Realizes keyboards are warm & resignation dates pre-date her. | Steady, observant (`voiceId "8"`). |
| **Marcus Bell (`M-0603`)** | AI Coworker — Audit | Keep routines neat; warns teammates about tile acoustics & CCTV. | Spots sealed-room contradictions and crossed-off roster names. | Brisk, practical (`voiceId "11"`). |
| **Daria Sato (`M-0604`)** | AI Coworker — Corridor | Stay calm; watches the fluorescent pitch and Thorne's behavior. | Notices repeated "Shift 01" badges and missing memories. | Measured, calm (`voiceId "4"` low). |
| **Mr. Crane (`PROCTOR-06`)** | Head of Floor Security | Restore compliance without raising his voice. | Absolute authority on Annex 06; executes Reconditioning. | Deep, polite, unhurried (`voiceId "3"`). |

---

## 4. Horror & Encounter Escalation (`StoryData.ENCOUNTERS`)

| Stage | ID | Kind | Narrative Staging | Owner |
| --- | --- | --- | --- | --- |
| 1 | `enc_01_peripheral` | `Peripheral` | Ambiguous corner movement / lighting dip (Level 07 discovery or Act IV). | Helium trigger / Neon cue |
| 2 | `enc_02_surveillance` | `SurveillanceAnomaly` | Unlogged figure visible via `04 WATCH` CCTV or observation point. | Helium + Codex CCTV |
| 3 | `enc_03_first_contact` | `FirstDirectScare` | Scripted, survivable first sighting of **Mr. Crane (`PROCTOR-06`)**. | Helium AI / Neon timing |
| 4 | `enc_04_pursuit` | `ActivePursuit` | Full patrol/investigate/pursue/search gameplay loop with noise & cameras. | Helium AI |
| 5 | `enc_05_capture` | `Capture` | 6.5 s clinical death film (`EMPLOYEE STATUS: DISCONTINUED`) → Spectate or Defeat. | Neon (`DeathSpectateController`) |
