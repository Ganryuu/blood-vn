<!-- NOT a new issue. The missing title bar on GNOME is already in #1901 "[ui] Linux: let an app
     draw its own title bar" (open, opened 2026-12-23): a comment there says GNOME's compositor has
     no xdg-decoration, and another gives `env -u WAYLAND_DISPLAY <bin>` as the way round it. The
     calls an app would need for a bar of its own are asked for in #10828 (move, resize), #10829
     (maximise, minimise) and #10830 (decoration negotiation), all open. This is a comment the
     owner may add to #1901: it adds a run on GNOME's own compositor with what was measured, and a
     small stop-gap for the host that needs no new API. Read on 2026-12-30. -->

A run on GNOME's own compositor, and a stop-gap that needs no new API.

**What happens.** `ui` 0.0.25, a plain `ui.app.Runner` window, on mutter 46.2 (Ubuntu 24.04's
package, started as `mutter --headless --wayland --virtual-monitor 1400x900` on a private bus).
The compositor lists these globals and no `zxdg_decoration_manager_v1`:

`gtk_shell1`, `wl_compositor`, `wl_data_device_manager`, `wl_output`, `wl_seat`, `wl_shm`,
`wl_subcompositor`, `wp_fractional_scale_manager_v1`, `wp_presentation`,
`wp_single_pixel_buffer_manager_v1`, `wp_viewporter`, `xdg_activation_v1`, `xdg_wm_base`,
`zwp_idle_inhibit_manager_v1`, `zwp_keyboard_shortcuts_inhibit_manager_v1`,
`zwp_linux_dmabuf_v1`, `zwp_pointer_constraints_v1`, `zwp_pointer_gestures_v1`,
`zwp_primary_selection_device_manager_v1`, `zwp_relative_pointer_manager_v1`,
`zwp_tablet_manager_v2`, `zwp_text_input_manager_v3`, `zxdg_exporter_v1`, `zxdg_exporter_v2`,
`zxdg_importer_v1`, `zxdg_importer_v2`, `zxdg_output_manager_v1`.

With `WAYLAND_DEBUG=1` the program's window is `get_toplevel`, `set_title`, `set_app_id`,
`set_min_size` and nothing about decorations: `create_toplevel` in `linux/wayland_linux.c` only
asks when `deco_mgr` was bound. So the window has no title bar, cannot be moved, and has no
close, minimise or maximise button. Nothing is printed. The code is the same at `d91143d`
(read, not run); 0.0.26 was not tried.

**The same program through X11.** Started on the same compositor with `WAYLAND_DISPLAY` unset
and `DISPLAY` at mutter's Xwayland, the window is framed by GNOME:
`_NET_FRAME_EXTENTS = 0, 0, 37, 0`, and the frame is a `mutter-x11-frames` window. With the
pointer driven through mutter's RemoteDesktop service (real compositor input, not XTEST):

| Action | Before | After |
|---|---|---|
| Drag the bar by 40, 40 | 1280x720 at 60,117 | 1280x720 at 99,157 |
| Click maximise | 1280x720 at 99,157 | 1400x863 at 0,37, `_NET_WM_STATE_MAXIMIZED_HORZ, _VERT` |
| Click maximise again | maximised | 1280x720 at 99,157 |
| Click minimise | `WM_STATE` Normal | `WM_STATE` Iconic, `_NET_WM_STATE_HIDDEN` |
| Click close | running | the program ends with 0 |

The window drew at each size, and a click inside it landed where it was aimed.

**A stop-gap for the host.** Until an app can draw a working bar, the host could do what the
comment above does by hand. `open_wayland` knows after its first round trip whether `deco_mgr` was
bound. When it was not, the window is an ordinary one (not a panel or a layer surface), and
`DISPLAY` is not empty, it can close the Wayland connection and report failure; `shell_linux.c`
already goes on to `open_x11` in that case, and GNOME frames the X11 window. A line on standard
error saying so, and a variable to keep the window on Wayland, would cover the people who want
the bare window. That is a few lines in two functions and no new API.

**What an app has to do today.** Ours starts itself again without `WAYLAND_DISPLAY` before it
opens the window, when `XDG_CURRENT_DESKTOP` lists GNOME. Two things made that clumsier than it
should be:

- It goes by the desktop's name, because the app has no way to ask the question itself: `ui`
  does not say whether the window got a system frame, and `std.sys.Net` has no Unix-domain
  socket to ask the compositor with. A query on the window ("framed by the system: yes, no,
  unknown") would let an app decide by fact.
- Replacing the running program is `std.sys.exec_replace`, which needs `std.sys.ProcSys`, a C
  service: the app's package had to declare `ffi: Ffi {}` for one call that `.Process` already
  implies. A `std.sys.Process` operation for it, under `.Process`, would keep such a package
  free of FFI.
