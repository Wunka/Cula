const std = @import("std");
const builtin = @import("builtin");
const build_zon = @import("build_zon");
const Allocator = std.mem.Allocator;
const Io = std.Io;
const Dir = Io.Dir;

const main = @import("main.zig");
const Files = main.Files;

const CubyzVersions = @This();

pub const GitSource = struct {
	url: []const u8,
	ref: []const u8,
};

pub const Source = union(enum) {
	git: GitSource,
};

pub const Config = struct {
	version: []const u8 = build_zon.version,
	name: []const u8,
	source: Source,
	commit: ?[]const u8 = null,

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

pub const Version = struct {
	id: []const u8,
	config: Config,
};

pub const InitError = Dir.CreateDirPathOpenError;

pub const BuildStatus = enum(u8) { none, progress, done, failed };

items: std.ArrayListUnmanaged(Version) = .empty,
arena: std.heap.ArenaAllocator,
root: Dir,
versionBuilding: std.atomic.Value(BuildStatus) = std.atomic.Value(BuildStatus).init(.none),
buildingFuture: ?std.Io.Future(void) = null,
versionFetching: std.atomic.Value(BuildStatus) = std.atomic.Value(BuildStatus).init(.none),
fetchingFuture: ?std.Io.Future(void) = null,

pub fn init(io: Io, gpa: Allocator, culaRoot: Dir) InitError!CubyzVersions {
	return .{
		.root = try openVersionsRoot(io, culaRoot),
		.arena = .init(gpa),
	};
}

pub fn deinit(self: *CubyzVersions, io: Io) void {
	if (self.buildingFuture) |*future| future.await(io);
	if (self.fetchingFuture) |*future| future.await(io);
	self.root.close(io);
	self.arena.deinit();
}

fn openVersionsRoot(io: Io, culaRoot: Dir) Dir.CreateDirPathOpenError!Dir {
	return culaRoot.createDirPathOpen(io, "versions", .{.open_options = .{.iterate = true}});
}

fn writeConfig(dir: Dir, io: Io, gpa: Allocator, config: Config) !void {
	var writer: Io.Writer.Allocating = .init(gpa);
	defer writer.deinit();

	try writer.writer.print("{f}", .{std.zon.fmt(config, .{})});
	try Files.writeAtomic(dir, io, "version.zon", writer.written());
}

pub fn loadAll(self: *CubyzVersions, io: Io) !void {
	self.items.clearRetainingCapacity();

	var it = self.root.iterate();
	while (try it.next(io)) |entry| {
		if (entry.kind != .directory) continue;

		var versionDir = try self.root.openDir(io, entry.name, .{});
		defer versionDir.close(io);

		const loaded = try Files.loadConfig(Config, io, versionDir, self.arena.allocator(), "version.zon");
		switch (loaded) {
			.ok => |config| {
				const id = try self.arena.allocator().dupe(u8, entry.name);
				try self.items.append(self.arena.allocator(), .{
					.id = id,
					.config = config,
				});
			},
			.breaking => {
				std.log.warn("Skipping version '{s}': incompatible version.zon", .{entry.name});
			},
		}
	}
}

pub fn create(self: *CubyzVersions, io: Io, gpa: Allocator, id: []const u8, config: Config) !Version {
	try self.root.createDirPath(io, id);
	var versionDir = try self.root.openDir(io, id, .{});
	defer versionDir.close(io);

	const storedConfig: Config = .{
		.name = try self.arena.allocator().dupe(u8, config.name),
		.source = switch (config.source) {
			.git => |git| .{.git = .{
				.url = try self.arena.allocator().dupe(u8, git.url),
				.ref = try self.arena.allocator().dupe(u8, git.ref),
			}},
		},
		.commit = if (config.commit) |commit| try self.arena.allocator().dupe(u8, commit) else null,
	};
	try writeConfig(versionDir, io, gpa, storedConfig);

	const versionEntry: Version = .{
		.id = try self.arena.allocator().dupe(u8, id),
		.config = storedConfig,
	};
	try self.items.append(self.arena.allocator(), versionEntry);
	return versionEntry;
}

pub fn openVersionDir(self: *const CubyzVersions, io: Io, id: []const u8) !Dir {
	return self.root.openDir(io, id, .{});
}

fn refCount(self: *const CubyzVersions, profiles: *const main.Profiles, id: []const u8) usize {
	_ = self;
	var count: usize = 0;
	for (profiles.items.items) |profile| {
		if (std.mem.eql(u8, profile.config.cubyzVersionId, id)) count += 1;
	}
	return count;
}

/// Deletes a version's directory and metadata if no profiles reference it anymore.
/// Call this after deleting a profile or changing a profile's Cubyz version.
pub fn deleteRef(self: *CubyzVersions, io: Io, profiles: *const main.Profiles, id: []const u8) !void {
	if (self.refCount(profiles, id) != 0) return;
	// TODO: also ensure no running fetch/build process for this version
	try self.root.deleteTree(io, id);

	for (self.items.items, 0..) |versionEntry, i| {
		if (std.mem.eql(u8, versionEntry.id, id)) {
			_ = self.items.swapRemove(i);
			break;
		}
	}
}

fn findVersion(self: *CubyzVersions, id: []const u8) ?*Version {
	for (self.items.items) |*versionEntry| {
		if (std.mem.eql(u8, versionEntry.id, id)) return versionEntry;
	}
	return null;
}

pub fn sourcePath(self: *const CubyzVersions, gpa: Allocator, culaRootPath: []const u8, id: []const u8) ![]u8 {
	_ = self;
	return Dir.path.join(gpa, &.{culaRootPath, "versions", id, "source"});
}

pub fn startFetch(self: *CubyzVersions, io: Io, gpa: Allocator, culaRootPath: []const u8, id: []const u8) !void {
	const versionEntry = self.findVersion(id) orelse return error.VersionNotFound;
	if (self.versionFetching.load(.monotonic) == .progress) return error.FetchInProgress;
	if (self.fetchingFuture) |*future| {
		future.await(io);
		self.fetchingFuture = null;
	}

	const source_path = try self.sourcePath(gpa, culaRootPath, id);
	defer gpa.free(source_path);

	const sourceRel = try std.fmt.allocPrint(gpa, "{s}/source", .{id});
	errdefer gpa.free(sourceRel);
	if (self.root.access(io, sourceRel, .{})) |_| {
		return error.SourceAlreadyExists;
	} else |err| {
		switch (err) {
			error.FileNotFound => {},
			else => return err,
		}
	}

	switch (versionEntry.config.source) {
		.git => |git| {
			const child = try gpa.create(std.process.Child);
			errdefer gpa.destroy(child);
			child.* = try std.process.spawn(io, .{
				.argv = &.{"git", "clone", "--depth", "1", "--branch", git.ref, git.url, source_path},
				.stdin = .ignore,
				.stdout = .inherit,
				.stderr = .inherit,
			});

			self.versionFetching.store(.progress, .release);
			self.fetchingFuture = io.async(struct {
				fn run(_io: Io, _child: *std.process.Child, _gpa: Allocator, _self: *CubyzVersions, _sourceRel: []u8) void {
					const term: std.process.Child.Term = _child.wait(_io) catch .{.exited = 255};
					const failed = switch (term) {
						.exited => |code| code != 0,
						else => true,
					};
					if (failed) {
						_self.root.deleteTree(_io, _sourceRel) catch {};
						_self.versionFetching.store(.failed, .release);
					} else {
						_self.versionFetching.store(.done, .release);
						// TODO: record commit hash and persist config
					}
					_gpa.destroy(_child);
					_gpa.free(_sourceRel);
				}
			}.run, .{io, child, gpa, self, sourceRel});
		},
	}
}

pub fn startBuild(self: *CubyzVersions, io: Io, gpa: Allocator, culaRootPath: []const u8, id: []const u8) !void {
	_ = self.findVersion(id) orelse return error.VersionNotFound;
	if (self.versionBuilding.load(.monotonic) == .progress) return error.BuildInProgress;
	if (self.buildingFuture) |*future| {
		future.await(io);
		self.buildingFuture = null;
	}

	const source_path = try self.sourcePath(gpa, culaRootPath, id);
	defer gpa.free(source_path);

	const child = try gpa.create(std.process.Child);
	errdefer gpa.destroy(child);
	child.* = try std.process.spawn(io, .{
		.argv = &.{"zig", "build"},
		.cwd = .{.path = source_path},
		.stdin = .ignore,
		.stdout = .inherit,
		.stderr = .inherit,
	});

	self.versionBuilding.store(.progress, .release);
	self.buildingFuture = io.async(struct {
		fn run(_io: Io, _child: *std.process.Child, _gpa: Allocator, _self: *CubyzVersions) void {
			const term: std.process.Child.Term = _child.wait(_io) catch .{.exited = 255};
			const failed = switch (term) {
				.exited => |code| code != 0,
				else => true,
			};
			_self.versionBuilding.store(if (failed) .failed else .done, .release);
			_gpa.destroy(_child);
		}
	}.run, .{io, child, gpa, self});
}

pub fn executablePath(self: *const CubyzVersions, gpa: Allocator, culaRootPath: []const u8, id: []const u8) ![]u8 {
	_ = self;
	const exe = if (builtin.target.os.tag == .windows) "Cubyz.exe" else "Cubyz";
	return Dir.path.join(gpa, &.{culaRootPath, "versions", id, "source", "zig-out", "bin", exe});
}
