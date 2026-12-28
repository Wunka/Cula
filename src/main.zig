const std = @import("std");
const builtin = @import("builtin");
const dvui = @import("dvui");

pub const Files = @import("Files.zig");

pub const main = dvui.App.main;
pub const panic = dvui.App.panic;

pub const dvui_app: dvui.App = .{
	.config = .{
		.options = .{
			.size = .{.w = 800.0, .h = 600.0},
			.min_size = .{.w = 250.0, .h = 350.0},
			.title = "Cula: A Cubyz Launcher",
			.app = "Cula",
			.org = "libreframe-org",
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

const AppState = struct {
	gitInstalled: bool = false,
	files: ?Files = null,
};

var appState: AppState = .{};

pub fn appInit(win: *dvui.Window) !void {
	orig_content_scale = win.content_scale;

	const main_init = dvui.App.main_init orelse return;
	const io = main_init.io;
	const gpa = main_init.gpa;

	const culaDir = main_init.environ_map.get("CULA_DIR") orelse "";
	const homePath = main_init.environ_map.get(if (builtin.target.os.tag == .windows) "USERPROFILE" else "HOME") orelse ".";
	if (culaDir.len > 0) {
		appState.files = try .initAt(io, gpa, culaDir);
	} else {
		appState.files = try .init(io, gpa, homePath);
	}
	git_check: {
		if (!std.process.can_spawn) break :git_check;
		var child = std.process.spawn(io, .{
			.argv = &.{"git", "--version"},
			.cwd = .inherit,
			.stdin = .ignore,
			.stdout = .ignore,
			.stderr = .ignore,
		}) catch {
			break :git_check;
		};
		defer child.kill(io);
		const term = child.wait(io) catch break :git_check;
		appState.gitInstalled = term.success();
	}
	std.log.debug("gitInstalled: {}", .{appState.gitInstalled});
}

pub fn appDeinit(win: *dvui.Window) void {
	_ = win;
	const main_init = dvui.App.main_init orelse return;
	if (appState.files) |*files| {
		files.deinit(main_init.io, main_init.gpa);
		appState.files = null;
	}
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

var pathInputBuff: [1024]u8 = @splat(0);

pub fn content() ?dvui.App.Result {
	const gpa = (dvui.App.main_init orelse return .close).gpa;
	const io = dvui.App.main_init.?.io;

	var tl = dvui.textLayout(@src(), .{}, .{.expand = .horizontal, .font = .theme(.title)});
	const lorem = "Cula: A Cubyz Launcher.\n";
	tl.addText(lorem, .{});
	tl.deinit();

	var exePath = dvui.textEntry(@src(), .{.placeholder = "Path to Cubyz executable", .text = .{.buffer = &pathInputBuff}}, .{});
	const cwd = exePath.textGet();
	exePath.deinit();

	if (dvui.button(@src(), "Play", .{}, .{})) {
		const joining = [_][]const u8{cwd, "zig-out/bin/Cubyz"};
		const argv = std.mem.join(gpa, "/", &joining) catch return .close;
		defer gpa.free(argv);

		var child = std.process.spawn(io, .{
			.argv = &.{argv},
			.cwd = .{.path = cwd},
			.stdin = .ignore,
			.stdout = .inherit,
			.stderr = .inherit,
		}) catch |err| {
			std.log.err("Could not start Cubyz: {s}", .{@errorName(err)});
			return .close;
		};
		std.log.debug("Cubyz started", .{});
		const term = child.wait(io) catch |err| {
			std.log.err("Could not wait on Cubyz: {s}", .{@errorName(err)});
			return .close;
		};
		std.log.debug("Cubyz exit: {f}\n", .{term});
	}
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
