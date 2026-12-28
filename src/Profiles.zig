const std = @import("std");
const build_zon = @import("build_zon");
const Allocator = std.mem.Allocator;
const Io = std.Io;
const Dir = Io.Dir;

const main = @import("main.zig");
const Files = main.Files;

const Profiles = @This();

pub const Config = struct {
	version: []const u8 = build_zon.version,
	name: []const u8,
	cubyzVersionId: []const u8,

	pub fn migrate(
		arena: Allocator,
		oldZon: [:0]const u8,
		oldVersion: std.SemanticVersion,
		newVersion: std.SemanticVersion,
	) Files.LoadConfigError!Files.LoadResult(@This()) {
		_ = arena; // autofix
		_ = oldZon; // autofix
		_ = oldVersion; // autofix
		_ = newVersion; // autofix
		return .breaking;
	}
};

pub const Profile = struct {
	id: []const u8,
	config: Config,
};

pub const InitError = Dir.CreateDirPathOpenError;

items: std.ArrayListUnmanaged(Profile) = .empty,
arena: std.heap.ArenaAllocator,
root: Dir,

pub fn init(io: Io, gpa: Allocator, culaRoot: Dir) InitError!Profiles {
	return .{
		.root = try openProfilesRoot(io, culaRoot),
		.arena = .init(gpa),
	};
}

pub fn deinit(self: *Profiles, io: Io) void {
	self.root.close(io);
	self.arena.deinit();
}

fn openProfilesRoot(io: Io, culaRoot: Dir) Dir.CreateDirPathOpenError!Dir {
	return culaRoot.createDirPathOpen(io, "profiles", .{.open_options = .{.iterate = true}});
}

pub fn loadAll(self: *Profiles, io: Io) !void {
	_ = self; // autofix
	_ = io; // autofix
	// TODO
}

pub fn create(self: *Profiles, io: Io, name: []const u8, cubyzVersionId: []const u8) !Profile {
	_ = self; // autofix
	_ = io; // autofix
	_ = name; // autofix
	_ = cubyzVersionId; // autofix
	// TODO
}

pub fn delete(self: *Profiles, io: Io, id: []const u8) !void {
	_ = self; // autofix
	_ = io; // autofix
	_ = id; // autofix
	// TODO
}

pub fn rename(self: *Profiles, io: Io, id: []const u8, newName: []const u8) !void {
	_ = self; // autofix
	_ = io; // autofix
	_ = id; // autofix
	_ = newName; // autofix
	// TODO
}

pub fn setCubyzVersion(self: *Profiles, io: Io, id: []const u8, newVersionId: []const u8) !void {
	_ = self; // autofix
	_ = io; // autofix
	_ = id; // autofix
	_ = newVersionId; // autofix
	// TODO
}

pub fn openProfileDir(self: *const Profiles, io: Io, id: []const u8) !Dir {
	_ = self; // autofix
	_ = io; // autofix
	_ = id; // autofix
	// TODO
}
