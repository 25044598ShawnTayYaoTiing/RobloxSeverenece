# AFTERSHIFT — Live Audio QA & Sound Test Results

- **Place:** `C:\RobloxProjects\.local\worktree-integrated\AFTERSHIFT_InternalAlpha.rbxl` (`feature/aftershift-alpha`)
- **Studio Mode:** Live Play Mode (`Client` + `Server` DataModels, `studio_id: a6e64b38-c0df-4ad5-aaf8-b727186ece90`)
- **Scope:** Full `SoundManager` catalog (23 sounds), 4 ambience zones, bus hierarchy & ducking, Roblox default `Died` (`uuhhh.mp3`) suppression across live death/respawn, spatial NPC `AudioTextToSpeech` + `AudioReverb` + `AudioEmitter` pipeline, rate-limit/debounce & `TypewriterBlip` fallback, and console output audit.

---

## Executive Summary

| Area | Status | Notes |
| --- | --- | --- |
| Bus Hierarchy (`Master -> UI, SFX, Ambience -> AmbienceDuck`) | **PASS** | Exact volumes verified: `Master=1.00`, `UI=0.85`, `SFX=0.90`, `Ambience=0.78`, `AmbienceDuck=1.00` (ducks to `0.35` under speech). |
| Ambience Loops (`LobbyRoomTone`, `FluorescentHum`, `HardwareAmbience`) | **PASS** | All 3 loops loaded (`IsLoaded=true`, `TimeLength > 0`), `0` fallbacks, clean crossfades across `Lobby`, `Annex`, `Recall`, `Silence`. |
| Sound Catalog (All 20 One-Shot / Gameplay / New Wave 1 Sounds) | **PASS** | 20/20 loaded (`IsLoaded=true`, `TimeLength > 0`), `0` broken ContentIds, `0` fallback events. |
| Default `Died` (`uuhhh.mp3`) Suppression (Pre-Death, Tamper, Live Death, Respawn) | **PASS** | `0` violations across 50 samples (7.5s) during live `hum.Health = 0` death & respawn; tamper attempts immediately reverted to `Volume=0`, `SoundId=""`. |
| Spatial NPC TTS Graph (`AudioTextToSpeech -> Wire -> AudioReverb -> Wire -> AudioEmitter`) | **PASS** | Verified on `Clara Vance`, `Officer Gideon Rook`, and `Director Aris Thorne` with `DefaultListenerLocation = Character`, `IsLoaded = true`, subtitle sync, and clean `AmbienceDuck` (`1.0 -> 0.35 -> 1.0`). |
| Rate-Limit / Debounce & `TypewriterBlip` Fallback | **PASS** | Rapid duplicate cue tripped `NPC debounce` (`rateLimitHits=1`) and off-screen PA cue fell back cleanly to `Blip` (`ttsFallbackCount=2`), with `AmbienceDuck` remaining un-stuck at `1.0`. |

---

## 1. Bus Hierarchy & Ambience Zone Mix

### Live `SoundService` Bus Volumes
- `Master`: `1.00`
- `Master.UI`: `0.85`
- `Master.SFX`: `0.90`
- `Master.Ambience`: `0.78`
- `Master.Ambience.AmbienceDuck`: `1.00` (idle) / `0.35` (active NPC speech)

### Ambience Loop Verification (`SoundService.AftershiftAudio`)

| Loop Key | Primary Asset ID | `IsLoaded` | `TimeLength` (s) | `SoundGroup` | `Lobby` Vol | `Annex` Vol | `Recall` Vol | `Silence` Vol | Fallbacks |
| --- | --- | :---: | ---: | --- | ---: | ---: | ---: | ---: | ---: |
| `LobbyRoomTone` | `rbxassetid://105172888326335` | `true` | `3.401` | `AmbienceDuck` | `0.100` (playing) | `0.000` (stopped) | `0.000` (stopped) | `0.000` (stopped) | `0` |
| `FluorescentHum` | `rbxassetid://4227579935` | `true` | `4.377` | `AmbienceDuck` | `0.000` (stopped) | `0.132` (playing) | `0.073` (playing) | `0.000` (stopped) | `0` |
| `HardwareAmbience` | `rbxassetid://4799902395` | `true` | `50.071` | `AmbienceDuck` | `0.000` (stopped) | `0.060` (playing) | `0.081` (playing) | `0.000` (stopped) | `0` |

*Note: `Annex` `FluorescentHum` includes the subtle `tension = 0.05` multiplier (`0.13 * (1 + 0.05 * 0.28) = 0.1318`).*

---

## 2. Full `SoundManager.SOUNDS` Catalog Audit (20 One-Shot / Gameplay Sounds)

Every sound was fired via `SoundManager.playUI` / `play2D` / `playSpatial` and probed for 2.3s (exceeding the 1.5s `watchLoadAndFallback` window).

| Sound Key | Bus | Spatial | Primary Asset ID | `IsLoaded` | `TimeLength` (s) | Volume | Measured Pitch | Fallback Triggered | Result |
| --- | --- | :---: | --- | :---: | ---: | ---: | ---: | :---: | :---: |
| `CrtBoot` | `UI` | `false` | `rbxassetid://9126027642` | `true` | `2.678` | `0.16` | `0.850` | No (`0`) | **PASS** |
| `OverlayFadeIn` | `UI` | `false` | `rbxassetid://9126027642` | `true` | `2.678` | `0.14` | `0.931` | No (`0`) | **PASS** |
| `TextReveal` | `UI` | `false` | `rbxassetid://73481731186697` | `true` | `0.145` | `0.08` | `1.236` | No (`0`) | **PASS** |
| `ButtonHover` | `UI` | `false` | `rbxassetid://9116493294` | `true` | `1.306` | `0.07` | `1.318` | No (`0`) | **PASS** |
| `ButtonClick` | `UI` | `false` | `rbxassetid://135388655505998` | `true` | `0.103` | `0.22` | `1.005` | No (`0`) | **PASS** |
| `CctvSwitch` | `UI` | `false` | `rbxassetid://135974740935089` | `true` | `0.549` | `0.20` | `0.938` | No (`0`) | **PASS** |
| `AlertChime` | `UI` | `false` | `rbxassetid://9119541859` | `true` | `0.291` | `0.18` | `1.036` | No (`0`) | **PASS** |
| `ShiftClockIn` | `SFX` | `true` | `rbxassetid://85909278533157` | `true` | `1.945` | `0.34` | `1.012` | No (`0`) | **PASS** |
| `ElevatorDing` | `SFX` | `true` | `rbxassetid://18192219147` | `true` | `2.144` | `0.32` | `0.964` | No (`0`) | **PASS** |
| `KeycardScan` | `SFX` | `true` | `rbxassetid://85909278533157` | `true` | `1.945` | `0.28` | `1.093` | No (`0`) | **PASS** |
| `DoorUnlock` | `SFX` | `true` | `rbxassetid://136011255198605` | `true` | `2.898` | `0.32` | `0.853` | No (`0`) | **PASS** |
| `CameraServo` | `SFX` | `true` | `rbxassetid://9118433430` | `true` | `1.201` | `0.14` | `0.834` | No (`0`) | **PASS** |
| `DistantFootstep` | `SFX` | `true` | `rbxasset://sounds/bfsl-minifigfoots1.mp3` | `true` | `2.161` | `0.24` | `0.903` | No (`0`) | **PASS** |
| `PowerOutage` | `SFX` | `false` | `rbxassetid://9126027642` | `true` | `2.678` | `0.32` | `0.649` | No (`0`) | **PASS** |
| `LockdownTone` | `SFX` | `false` | `rbxassetid://9119541859` | `true` | `0.291` | `0.30` | `0.650` | No (`0`) | **PASS** |
| `TorchClick` *(new)* | `UI` | `false` | `rbxassetid://135388655505998` | `true` | `0.103` | `0.19` | `1.150` | No (`0`) | **PASS** |
| `HandbookPage` *(new)* | `UI` | `false` | `rbxassetid://73481731186697` | `true` | `0.145` | `0.14` | `0.848` | No (`0`) | **PASS** |
| `ReinstatementChime` *(new)* | `UI` | `false` | `rbxassetid://18192219147` | `true` | `2.144` | `0.22` | `1.085` | No (`0`) | **PASS** |
| `StaticPing` *(new)* | `UI` | `false` | `rbxassetid://9119541859` | `true` | `0.291` | `0.15` | `1.172` | No (`0`) | **PASS** |
| `CaptureSting` *(new)* | `SFX` | `false` | `rbxassetid://9126027642` | `true` | `2.678` | `0.30` | `0.531` | No (`0`) | **PASS** |

- `SoundManager.getDiagnostics().soundCount`: `23` (20 one-shots + 3 ambience loops)
- `SoundManager.getDiagnostics().fallbackEvents`: `{}` (zero fallbacks required)

---

## 3. Default Character `Died` (`uuhhh.mp3`) Suppression Proof

Tested against `LocalPlayer` (`Workspace.TheOwnerOfStudio.HumanoidRootPart.Died`) via `PlayerController.luau`:

1. **Initial Spawn State:** `Volume = 0`, `SoundId = ""`, `IsPlaying = false`.
2. **Property Tamper Resistance:** Setting `Died.Volume = 0.65` and `Died.SoundId = "rbxasset://sounds/uuhhh.mp3"` was immediately reverted by `GetPropertyChangedSignal` guards back to `Volume = 0`, `SoundId = ""`, `IsPlaying = false`.
3. **Live Death & Respawn Cycle (`Server`: `hum.Health = 0`):**
   - `Humanoid.Died` fired: `true`
   - Continuous client sampling over `7.5s` (`50` samples at `150ms`): **`0` violations** (`Volume` never non-zero, `SoundId` never non-empty, `IsPlaying` never `true`).
   - Post-respawn character (`Health = 100`): `HumanoidRootPart.Died` re-hooked automatically (`Volume = 0`, `SoundId = ""`, `IsPlaying = false`).

---

## 4. Spatial NPC Voice (`AudioTextToSpeech` + `AudioReverb` + `AudioEmitter`) Audit

- `SoundService.DefaultListenerLocation`: `Enum.ListenerLocation.Character` (**PASS**)
- Registered voice profiles (`NpcVoiceProfiles.BY_ID`): `11` unique profiles (**PASS**)
- Live `DialogueCue` delivery from `Server` to `Client`:

| NPC Model | `VoiceId` | `Pitch` | `Speed` | `Volume` | `IsLoaded` | `TimeLength` (s) | `AudioReverb` (`Wet` / `Decay`) | Wires (`TTS->Rev`, `Sheet->Rev`, `Rev->Emit`) | Result |
| --- | :---: | ---: | ---: | ---: | :---: | ---: | --- | :---: | :---: |
| `NPC_Clara Vance` | `"4"` | `+0.40` | `0.96` | `2.8` | `true` | `3.379` | `-14 dB` / `1.45s` | All `true` | **PASS** |
| `NPC_Officer Gideon Rook` | `"3"` | `-2.80` | `0.84` | `3.0` | `true` | `3.994` | `-14 dB` / `1.45s` | All `true` | **PASS** |
| `NPC_Director Aris Thorne` | `"1"` | `-1.60` | `0.90` | `3.0` | `true` | `8.266` | `-14 dB` / `1.45s` | All `true` | **PASS** |

- **Ambience Ducking (`AmbienceDuck.Volume`):**
  - Before speech: `1.000`
  - Minimum during active TTS playback: `0.350`
  - After speech completion: `1.000` (cleanly released, no stuck ducking)
- **Subtitle Sync:** Confirmed visible `TextLabel` updates in `PlayerGui` matching live speaker (`Clara Vance`) and line text (`"Good evening. Your intake dossier is rea..."`).
- **Debounce / Rate-Limit & `TypewriterBlip` Fallback (`NpcVoiceController.getAudioStatus()`):**
  - Rapid duplicate call within `0.35s` triggered `NPC debounce` (`rateLimitHits = 1`, `ttsFallbackCount = 1`, `lastMode = "Blip"`).
  - Off-screen speaker (`"PA Intercom"`, no 3D NPC model) fell back cleanly to `TypewriterBlip` (`ttsFallbackCount = 2`, `lastMode = "Blip"`), leaving `AmbienceDuck.Volume = 1.000`.

---

## 5. Mix Balance & Console Output Summary

### Mix Balance Notes
- Ambience beds sit quietly at `0.07–0.13` under `Ambience (0.78)` and duck by `65%` (`AmbienceDuck = 0.35`) during NPC dialogue, ensuring UI clicks (`0.07–0.22` under `UI = 0.85`), gameplay SFX (`0.14–0.34` under `SFX = 0.90`), and spatial NPC TTS (`2.6–3.2` with `-14 dB` atrium reverb) remain clearly intelligible without harsh peaks.
- `CaptureSting` is capped conservatively at `volume = 0.30`, `pitch = 0.55`, `maxDuration = 1.4s` (restrained low relay cut, never an ear-shattering jumpscare sting).

### Console Output Summary
- **0 audio asset load failures** across all 23 `SoundManager.SOUNDS` IDs.
- **Pre-existing unrelated warning (3x on startup):** `ContentId: rbxassetid://203785492 failed due to: Asset type does not match requested type` (not in `SoundManager` or `NpcVoiceController`).
- **Expected suppression side-effect (1x on live death):** `Failed to load sound : FilteredAudio` when Roblox's built-in `RbxCharacterSounds` attempted to play the intentionally emptied `HumanoidRootPart.Died` (`SoundId = ""`, `Volume = 0`), confirming `uuhhh.mp3` was completely blocked.

---

## 6. Remaining Limitations

- **Perceptual loudness & headphone/speaker balance:** Studio Play Mode verifies `IsLoaded`, `TimeLength`, bus math, ducking curves, and zero broken ContentIds programmatically, but final subjective loudness tuning (headphone vs. mobile speaker mix, spatial attenuation feel across corridors, and TTS intelligibility over live multiplayer voice chat) should still be verified by ear in a live Roblox client session.
- **Multi-client TTS quota under load:** Per-client rate limiting (`3/sec`, `6/min`) was verified locally; multi-player server-wide TTS concurrency should be monitored during multi-user Internal Alpha playtests.
