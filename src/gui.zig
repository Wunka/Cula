const std = @import("std");
const dvui = @import("dvui");

const main = @import("main.zig");
pub const profiles = @import("gui/profiles.zig");

pub fn draw(appState: *main.AppState, io: std.Io, gpa: std.mem.Allocator) error{OutOfMemory}!?dvui.App.Result {
	var tl = dvui.textLayout(@src(), .{}, .{.expand = .horizontal, .font = .theme(.title)});
	tl.addText("Cula: A Cubyz Launcher.\n", .{});
	tl.deinit();

	try profiles.draw(appState, io, gpa);

	return .ok;
}
