const std = @import("std");
const dvui = @import("dvui");

const main = @import("../main.zig");

pub fn draw(appState: *main.AppState, _: std.Io, gpa: std.mem.Allocator) error{OutOfMemory}!void {
	const profiles = appState.profiles orelse return;
	const entries: [][]const u8 = try gpa.alloc([]const u8, profiles.items.items.len);
	defer gpa.free(entries);
	var choice: ?usize = null;
	for (profiles.items.items, entries, 0..) |profile, *name, i| {
		name.* = profile.id;
		if (appState.selectedProfileId != null and std.mem.eql(u8, profile.id, appState.selectedProfileId.?)) {
			choice = i;
		}
	}

	if (dvui.dropdown(@src(), entries, .{.choice_nullable = &choice}, .{}, .{})) {}
}
