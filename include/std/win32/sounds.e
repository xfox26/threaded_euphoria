--****
-- # Windows Sound
--
-- Thin Win32 wrapper around `user32.dll`'s `MessageBeep` API for playing
-- standard Windows system event sounds.
--
-- - **Namespace:** `sound`
-- - **Include:** `include std/win32/sounds.e`
-- - **Thread-Safety:** Single-thread (module-level lazy DLL binding globals)
-- - **Platforms:** Windows only
--
-- > [!WARNING]
-- > **Windows-only:** This module calls `dll:open_dll("user32.dll")` and
-- > `MessageBeep` without an `ifdef WINDOWS` guard, so calling `sound()` on
-- > Linux, macOS, or BSD will fail. Note also that the lazy-init check
-- > `if not object(xMessageBeep)` in the current implementation references an
-- > unassigned variable, which triggers an unassigned-variable error at runtime
-- > under `eui` / `euc` until fixed in a future release.
--
-- > [!NOTE]
-- > Intended for interactive Windows desktop applications. Avoid invoking in
-- > headless CI or non-interactive automated runs.

namespace sound

include std/dll.e

--**
-- Standard Win32 `MessageBeep` sound event type constants.
--
-- **See Also:**
-- `sound()`
public constant
	--** Default system beep (`0x00`).
	SND_DEFAULT     = 0x00,
	--** Critical stop sound (`0x10`).
	SND_STOP        = 0x10,
	--** Question sound (`0x20`).
	SND_QUESTION    = 0x20,
	--** Exclamation / warning sound (`0x30`).
	SND_EXCLAMATION = 0x30,
	--** Asterisk / information sound (`0x40`).
	SND_ASTERISK    = 0x40,
	$


integer xMessageBeep
atom xUser32
--**
-- Play a standard Windows system event sound via `MessageBeep`.
--
-- **Parameters:**
-- - `sound_type` (`atom`, default `SND_DEFAULT`): One of `SND_DEFAULT`,
--   `SND_STOP`, `SND_QUESTION`, `SND_EXCLAMATION`, or `SND_ASTERISK`.
--
-- > [!WARNING]
-- > Windows-only (`user32.dll`). Guard includes/calls with `ifdef WINDOWS`.
--
-- **Example:**
-- ```euphoria
-- ifdef WINDOWS then
--     include std/win32/sounds.e
--     sound(SND_EXCLAMATION)
-- end ifdef
-- ```
--
-- **See Also:**
-- `SND_DEFAULT`, `SND_EXCLAMATION`, `SND_STOP`, `std/win32/msgbox.e`
public procedure sound( atom sound_type = SND_DEFAULT )
	if not object(xMessageBeep) then
		xUser32 = dll:open_dll("user32.dll")
		xMessageBeep   = dll:define_c_proc(xUser32, "MessageBeep", {C_UINT})
	end if
    c_proc( xMessageBeep, { sound_type } )
end procedure
