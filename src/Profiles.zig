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
/// arena that is only used for the long lived allocations and easy free of items. Future changes could remove this.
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

fn writeConfig(dir: Dir, io: Io, gpa: Allocator, config: Config) !void {
	var writer: Io.Writer.Allocating = .init(gpa);
	defer writer.deinit();

	try writer.writer.print("{f}", .{std.zon.fmt(config, .{})});
	try Files.writeAtomic(dir, io, "profile.zon", writer.written());
}

pub fn loadAll(self: *Profiles, io: Io) !void {
	self.items.clearRetainingCapacity();

	var it = self.root.iterate();
	while (try it.next(io)) |entry| {
		if (entry.kind != .directory) continue;

		var profileDir = try self.root.openDir(io, entry.name, .{});
		defer profileDir.close(io);

		const loaded = try Files.loadConfig(Config, io, profileDir, self.arena.allocator(), "profile.zon");
		switch (loaded) {
			.ok => |config| {
				const id = try self.arena.allocator().dupe(u8, entry.name);
				try self.items.append(self.arena.allocator(), .{
					.id = id,
					.config = config,
				});
			},
			.breaking => {
				std.log.warn("Skipping profile '{s}': incompatible profile.zon", .{entry.name});
			},
		}
	}
}

pub fn create(self: *Profiles, io: Io, gpa: Allocator, name: []const u8, cubyzVersionId: []const u8) !Profile {
	const id = name; // TODO: generate a safe/stable id

	try self.root.createDirPath(io, id);
	var profileDir = try self.root.openDir(io, id, .{});
	defer profileDir.close(io);
	try profileDir.createDirPath(io, "assets");

	const config: Config = .{
		.name = try self.arena.allocator().dupe(u8, name),
		.cubyzVersionId = try self.arena.allocator().dupe(u8, cubyzVersionId),
	};
	try writeConfig(profileDir, io, gpa, config);

	const profile: Profile = .{
		.id = try self.arena.allocator().dupe(u8, id),
		.config = config,
	};
	try self.items.append(self.arena.allocator(), profile);
	return profile;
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
	return self.root.openDir(io, id, .{});
}
