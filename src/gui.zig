const std = @import("std");
const dvui = @import("dvui");

const main = @import("main.zig");
pub const profiles = @import("gui/profiles.zig");

pub fn draw(appState: *main.AppState, io: std.Io, gpa: std.mem.Allocator) error{OutOfMemory}!?dvui.App.Result {
	var tl = dvui.textLayout(@src(), .{}, .{.expand = .horizontal, .font = .theme(.title)});
	tl.addText("Cula: A Cubyz Launcher.\n", .{});
	tl.deinit();

	if (appState.files == null or appState.profiles == null or appState.cubyzVersions == null) {
		dvui.label(@src(), "Launcher not initialized.", .{}, .{});
		return null;
	}

	const files: *main.Files = if (appState.files) |*f| f else unreachable;
	const profilesState: *main.Profiles = if (appState.profiles) |*p| p else unreachable;
	const versions: *main.CubyzVersions = if (appState.cubyzVersions) |*v| v else unreachable;

	if (dvui.button(@src(), "Create default profile/version", .{}, .{})) {
		if (versions.items.items.len == 0) {
			_ = versions.create(io, gpa, "master", .{
				.name = "Cubyz master",
				.source = .{.git = .{
					.url = "https://github.com/PixelGuys/Cubyz.git",
					.ref = "master",
				}},
			}) catch |err| {
				std.log.err("Failed to create version: {s}", .{@errorName(err)});
			};
		}

		if (profilesState.items.items.len == 0) {
			const profile = profilesState.create(io, gpa, "default", "master") catch |err| blk: {
				std.log.err("Failed to create profile: {s}", .{@errorName(err)});
				break :blk null;
			};
			if (profile) |p| {
				appState.selectedProfileId = p.id;
			}
		} else if (appState.selectedProfileId == null) {
			appState.selectedProfileId = profilesState.items.items[0].id;
		}
	}

	if (appState.selectedProfileId) |selected| {
		dvui.label(@src(), "Selected profile: {s}", .{selected}, .{});
	} else {
		dvui.label(@src(), "Selected profile: none", .{}, .{});
	}

	if (dvui.button(@src(), "Fetch", .{}, .{})) {
		versions.startFetch(io, gpa, files.root_path, "master") catch |err| {
			std.log.err("Fetch failed: {s}", .{@errorName(err)});
		};
	}

	const fetchStatus = versions.versionFetching.load(.acquire);
	dvui.label(@src(), "Fetch status: {s}", .{@tagName(fetchStatus)}, .{});

	if (dvui.button(@src(), "Build", .{}, .{})) {
		versions.startBuild(io, gpa, files.root_path, "master") catch |err| {
			std.log.err("Build failed: {s}", .{@errorName(err)});
		};
	}

	const status = versions.versionBuilding.load(.acquire);
	dvui.label(@src(), "Build status: {s}", .{@tagName(status)}, .{});

	if (dvui.button(@src(), "Play", .{}, .{})) {
		const exePath = versions.executablePath(gpa, files.root_path, "master") catch |err| blk: {
			std.log.err("Failed to get executable path: {s}", .{@errorName(err)});
			break :blk null;
		};
		if (exePath) |exe| {
			defer gpa.free(exe);
			// TODO: use profile dir as cwd once profile assets/launch config are set up.
			const cwd = versions.sourcePath(gpa, files.root_path, "master") catch null;
			defer if (cwd) |p| gpa.free(p);

			if (cwd) |cwdPath| {
				appState.cubyzProcess = std.process.spawn(io, .{
					.argv = &.{exe},
					.cwd = .{.path = cwdPath},
					.stdin = .ignore,
					.stdout = .inherit,
					.stderr = .inherit,
				}) catch |err| blk: {
					std.log.err("Failed to start Cubyz: {s}", .{@errorName(err)});
					break :blk null;
				};
			}
		}
	}

	try profiles.draw(appState, io, gpa);

	return null;
}
