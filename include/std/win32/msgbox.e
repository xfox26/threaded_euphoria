--****
-- # Windows Message Box
--
-- Thin Win32 wrapper around `user32.dll`'s `MessageBoxA` API for displaying
-- modal dialog boxes with a title, message text, icon, and push buttons.
--
-- - **Namespace:** `msgbox`
-- - **Include:** `include std/win32/msgbox.e`
-- - **Thread-Safety:** Single-thread (GUI modal dialog wrapper; Win32 UI calls
--   belong on the application's UI thread)
-- - **Platforms:** Windows only (`ifdef WINDOWS`)
--
-- > [!WARNING]
-- > **Windows-only & blocking modal UI:**
-- > - The `user32.dll` bindings are loaded inside `ifdef WINDOWS`. On Linux,
-- >   macOS, or BSD, calling `message_box()` fails because `msgbox_id` and
-- >   `get_active_id` are never initialized.
-- > - `message_box()` blocks until a user clicks a button. Never invoke it in
-- >   headless CI, automated scripts, or non-interactive shells — passing
-- >   `-batch` to `eui.exe` suppresses Euphoria's own exit prompt, **not**
-- >   Win32 modal dialogs.
--
-- > [!TIP]
-- > For cross-platform modern GUIs, see the **`eu-lvgl`** Bundle extension.

namespace msgbox

include std/dll.e
include std/machine.e

without warning

--****
-- ## Style Constants
--
-- Bitflag values passed individually or combined (in a sequence OR'd together)
-- as the `style` argument to `message_box()`.

public constant
	--** Buttons: Abort, Retry, Ignore.
	MB_ABORTRETRYIGNORE = #02,
	--** Application-modal: user must respond before interacting with the owning window.
	MB_APPLMODAL = #00,
	--** Display the dialog on the default interactive desktop (for services).
	MB_DEFAULT_DESKTOP_ONLY = #20000,
	--** First button is the default button.
	MB_DEFBUTTON1 = #00,
	--** Second button is the default button.
	MB_DEFBUTTON2 = #100,
	--** Third button is the default button.
	MB_DEFBUTTON3 = #200,
	--** Fourth button is the default button.
	MB_DEFBUTTON4 = #300,
	--** Add a Help button that generates a `WM_HELP` event.
	MB_HELP = #4000,
	--** Information icon (lowercase `i` in a circle; alias of `MB_ICONINFORMATION`).
	MB_ICONASTERISK = #40,
	--** Error / stop icon (alias of `MB_ICONHAND`).
	MB_ICONERROR = #10,
	--** Exclamation-point warning icon.
	MB_ICONEXCLAMATION = #30,
	--** Error / hand icon (same value as `MB_ICONERROR`).
	MB_ICONHAND = MB_ICONERROR,
	--** Information icon (lowercase `i` in a circle).
	MB_ICONINFORMATION = MB_ICONASTERISK,
	--** Question-mark icon.
	MB_ICONQUESTION = #20,
	--** Error / stop icon (alias of `MB_ICONHAND`).
	MB_ICONSTOP = MB_ICONHAND,
	--** Warning exclamation icon (alias of `MB_ICONEXCLAMATION`).
	MB_ICONWARNING = MB_ICONEXCLAMATION,
	--** One push button: OK.
	MB_OK = #00,
	--** Two push buttons: OK and Cancel.
	MB_OKCANCEL = #01,
	--** Two push buttons: Retry and Cancel.
	MB_RETRYCANCEL = #05,
	--** Right-justify the message text.
	MB_RIGHT = #80000,
	--** Use right-to-left reading order (for Hebrew and Arabic locales).
	MB_RTLREADING = #100000,
	--** Display from a background service even when no user is logged on.
	MB_SERVICE_NOTIFICATION = #40000,
	--** Bring the message box to the foreground.
	MB_SETFOREGROUND = #10000,
	--** System-modal: stays on top until dismissed.
	MB_SYSTEMMODAL  = #1000,
	--** Task-modal: blocks all top-level windows belonging to the current thread.
	MB_TASKMODAL = #2000,
	--** Two push buttons: Yes and No.
	MB_YESNO = #04,
	--** Three push buttons: Yes, No, and Cancel.
	MB_YESNOCANCEL = #03

--****
-- ## Return Value Constants
--
-- Values returned by `message_box()` identifying the button clicked (`0` means
-- failure).

public constant
	--** Abort button was selected.
	IDABORT = 3,
	--** Cancel button was selected.
	IDCANCEL = 2,
	--** Ignore button was selected.
	IDIGNORE = 5,
	--** No button was selected.
	IDNO = 7,
	--** OK button was selected.
	IDOK = 1,
	--** Retry button was selected.
	IDRETRY = 4,
	--** Yes button was selected.
	IDYES = 6

atom lib
integer msgbox_id, get_active_id

ifdef WINDOWS then
	lib = dll:open_dll("user32.dll")
	msgbox_id = dll:define_c_func(lib, "MessageBoxA", {C_POINTER, C_POINTER, 
												   C_POINTER, C_UINT}, C_INT)
	if msgbox_id = -1 then
		puts(2, "couldn't find MessageBoxA\n")
		abort(1)
	end if

	get_active_id = dll:define_c_func(lib, "GetActiveWindow", {}, C_POINTER)
	if get_active_id = -1 then
		puts(2, "couldn't find GetActiveWindow\n")
		abort(1)
	end if
end ifdef

--****
-- ## Routines

--**
-- Display a modal Win32 message box with a message, title, buttons, and icon.
--
-- If `style` is a sequence of `MB_*` constants, its elements are bitwise OR'd
-- together automatically.
--
-- **Parameters:**
-- - `text` (`sequence`): Message text displayed inside the dialog body.
-- - `title` (`sequence`): Title bar caption.
-- - `style` (`object`): A single `MB_*` constant or a sequence of `MB_*`
--   constants defining buttons, icon, and modality.
--
-- **Returns:**
-- `integer` — One of `IDABORT`, `IDCANCEL`, `IDIGNORE`, `IDNO`, `IDOK`,
-- `IDRETRY`, or `IDYES` indicating which button was clicked, or `0` on failure.
--
-- > [!WARNING]
-- > Windows-only and **blocking**: waits for user input and uses ANSI
-- > `MessageBoxA`. Guard calls with `ifdef WINDOWS` and do not invoke in
-- > headless or `-batch` automated runs.
--
-- **Example:**
-- ```euphoria
-- ifdef WINDOWS then
--     include std/win32/msgbox.e
--     integer ans = message_box("Continue?", "Confirm",
--         {MB_YESNO, MB_ICONQUESTION})
--     if ans = IDYES then
--         -- proceed
--     end if
-- end ifdef
-- ```
--
-- **See Also:**
-- `MB_OK`, `MB_YESNO`, `MB_ICONINFORMATION`, `IDOK`, `IDYES`, `std/win32/sounds.e`
public function message_box(sequence text, sequence title, object style)
	integer or_style
	atom text_ptr, title_ptr, ret
	
	text_ptr = machine:allocate_string(text)
	if not text_ptr then
		return 0
	end if
	title_ptr = machine:allocate_string(title)
	if not title_ptr then
		machine:free(text_ptr)
		return 0
	end if
	if atom(style) then
		or_style = style
	else
		or_style = 0
		for i = 1 to length(style) do
			or_style = or_bits(or_style, style[i])
		end for
	end if
	
	ret = c_func(msgbox_id, {c_func(get_active_id, {}), 
							 text_ptr, title_ptr, or_style})
	machine:free(text_ptr)
	machine:free(title_ptr)

	return ret
end function

