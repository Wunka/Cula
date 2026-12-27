const std = @import("std");
const dvui = @import("dvui");

pub const main = dvui.App.main;
pub const panic = dvui.App.panic;

pub const dvui_app: dvui.App = .{
	.config = .{
		.options = .{
			.size = .{.w = 800.0, .h = 600.0},
			.min_size = .{.w = 250.0, .h = 350.0},
			.title = "Cula: A Cubyz Launcher",
			.app = "Cula",
			.org = "Cula",
			.window_init_options = .{
				.keybinds_zoom = true, // Helps accessibility
				.theme = dvui.Theme.builtin.dracula,
			},
		},
	},
	.frameFn = appFrame,
	.initFn = appInit,
	.deinitFn = appDeinit,
};

pub const std_options: std.Options = .{
	.logFn = dvui.App.logFn,
	.log_scope_levels = &.{.{
		.scope = .debug,
		.level = .debug,
	}},
};

var orig_content_scale: f32 = 1.0;
var warn_on_quit_closing: bool = false;

pub fn appInit(win: *dvui.Window) !void {
	orig_content_scale = win.content_scale;
}

pub fn appDeinit(win: *dvui.Window) void {
	_ = win;
}

pub fn appFrame() !dvui.App.Result {
	{
		var scroll = dvui.scrollArea(@src(), .{}, .{.expand = .both, .style = .window});
		defer scroll.deinit();

		if (content()) |res| return res;

		if (warn_on_quit_closing) return .close;

		const wd = dvui.currentWindow().data();
		for (dvui.events()) |*e| {
			if (!dvui.eventMatchSimple(e, wd)) continue;

			if ((e.evt == .window and e.evt.window.action == .close) or (e.evt == .app and e.evt.app.action == .quit)) {
				e.handle(@src(), wd);

				const warnAfter: dvui.DialogCallAfterFn = struct {
					fn warnAfter(_: dvui.Id, response: dvui.enums.DialogResponse) !void {
						if (response == .ok) warn_on_quit_closing = true;
					}
				}.warnAfter;

				dvui.dialog(@src(), .{}, .{.message = "Really Quit?", .cancel_label = "Cancel", .callafterFn = warnAfter});
			}
		}
	}

	// after everything else, try pinch zoom
	globalPinchZoom();

	return .ok;
}

pub fn content() ?dvui.App.Result {
	var tl = dvui.textLayout(@src(), .{}, .{.expand = .horizontal, .font = .theme(.title)});
	const lorem = "Cula: A Cubyz Launcher.\n";
	tl.addText(lorem, .{});
	tl.deinit();

	return null;
}

pub fn globalPinchZoom() void {
	const uniqueId = dvui.parentGet().extendId(@src(), 0);
	const scale_gesture = dvui.dataGetPtrDefault(null, uniqueId, "scale_gesture", f32, 1.0);

	const evts = dvui.events();
	for (evts) |*e| {
		// only thing we care about now is if someone else already handled it
		if (!e.handled and e.evt == .mouse) {
			if (e.evt.mouse.action == .pinch_begin) {
				scale_gesture.* = dvui.currentWindow().content_scale;
			} else if (e.evt.mouse.action == .pinch_update) {
				dvui.currentWindow().content_scale = scale_gesture.**e.evt.mouse.action.pinch_update;
			}
		}
	}
}
