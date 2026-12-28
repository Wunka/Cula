const std = @import("std");
const builtin = @import("builtin");
const build_zon = @import("build_zon");
const Allocator = std.mem.Allocator;
const Io = std.Io;
const Dir = Io.Dir;
const File = Io.File;

const Files = @This();

pub fn LoadResult(comptime ConfigType: type) type {
	return union(enum) {
		ok: ConfigType,
		breaking: void,
	};
}

/// This is the config which is also written as a config.zon file on the system
pub const Config = struct {
	version: []const u8 = build_zon.version,

	pub fn migrate(arena: Allocator, oldZon: [:0]const u8, oldVersion: std.SemanticVersion, newVersion: std.SemanticVersion) LoadConfigError!LoadResult(@This()) {
		_ = arena; // autofix
		_ = oldZon; // autofix
		_ = oldVersion; // autofix
		_ = newVersion; // autofix
		return .breaking;
	}
};

pub const ReadConfigError = Dir.ReadFileAllocError || error{ParseZon};
pub const WriteAtomicError = Dir.CreateFileAtomicError || File.Writer.Error || File.Atomic.ReplaceError;
pub const WriteConfigError = WriteAtomicError || Io.Writer.Error;
pub const LoadConfigError = ReadConfigError || error{ InvalidVersion, Overflow };
pub const InitError = Allocator.Error || Dir.CreateDirPathOpenError || LoadConfigError || WriteConfigError;

arena: std.heap.ArenaAllocator,
config: Config = .{},
root: Dir,
root_path: []u8,

pub fn init(io: Io, gpa: Allocator, home_path: []const u8) InitError!Files {
	const root_path = blk: {
		if (builtin.target.os.tag == .windows) {
			break :blk try Dir.path.join(gpa, &.{home_path, "Saved Games", "Cula"});
		} else {
			break :blk try Dir.path.join(gpa, &.{home_path, ".cula"});
		}
	};
	errdefer gpa.free(root_path);
	return initOwned(io, gpa, root_path);
}

pub fn initAt(io: Io, gpa: Allocator, path: []const u8) InitError!Files {
	const root_path = try gpa.dupe(u8, path);
	errdefer gpa.free(root_path);
	return initOwned(io, gpa, root_path);
}

fn initOwned(io: Io, gpa: Allocator, root_path: []u8) InitError!Files {
	const root = try Dir.cwd().createDirPathOpen(io, root_path, .{});
	errdefer root.close(io);

	var arena: std.heap.ArenaAllocator = .init(gpa);
	errdefer arena.deinit();

	const config: Config = blk: {
		const loaded = loadConfig(Config, io, root, arena.allocator(), "config.zon") catch |err| switch (err) {
			error.FileNotFound => {
				const default: Config = .{};
				try writeConfig(root, io, gpa, default);
				break :blk default;
			},
			else => return err,
		};
		switch (loaded) {
			.ok => |cfg| break :blk cfg,
			.breaking => {
				const default: Config = .{};
				try writeConfig(root, io, gpa, default);
				break :blk default;
			},
		}
	};

	return .{
		.arena = arena,
		.config = config,
		.root = root,
		.root_path = root_path,
	};
}

pub fn deinit(self: *Files, io: Io, gpa: Allocator) void {
	self.root.close(io);
	self.arena.deinit();
	gpa.free(self.root_path);
}

pub fn readConfig(root: Dir, io: Io, arena: Allocator) ReadConfigError!Config {
	const content = try root.readFileAllocOptions(io, "config.zon", arena, .unlimited, .of(u8), 0);
	var diagnostics: std.zon.parse.Diagnostics = undefined;
	return std.zon.parse.fromSlice(Config, .{
		.arena = arena,
		.gpa = arena,
		.diagnostics = &diagnostics,
		.source = content,
	}) catch |err| switch (err) {
		error.OutOfMemory => return err,
		error.ParseZon => {
			diagnostics.log("config.zon");
			return err;
		},
	};
}

pub fn writeConfig(root: Dir, io: Io, gpa: Allocator, config: Config) WriteConfigError!void {
	var writer: Io.Writer.Allocating = .init(gpa);
	defer writer.deinit();

	try writer.writer.print("{f}", .{std.zon.fmt(config, .{})});
	try writeAtomic(root, io, "config.zon", writer.written());
}

pub fn loadConfig(comptime ConfigType: type, io: Io, dir: Dir, arena: Allocator, sub_path: []const u8) LoadConfigError!LoadResult(ConfigType) {
	const source = try dir.readFileAllocOptions(io, sub_path, arena, .unlimited, .of(u8), 0);

	const Probe = struct {
		version: []const u8,
	};
	var diagnostics: std.zon.parse.Diagnostics = undefined;
	const probe = std.zon.parse.fromSlice(Probe, .{
		.gpa = arena,
		.arena = arena,
		.source = source,
		.diagnostics = &diagnostics,
		.ignore_unknown_fields = true,
	}) catch |err| switch (err) {
		error.OutOfMemory => return err,
		error.ParseZon => {
			diagnostics.log(sub_path);
			return err;
		},
	};

	const fileVersion = try std.SemanticVersion.parse(probe.version);
	const currentVersion = try std.SemanticVersion.parse(build_zon.version);
	if (fileVersion.order(currentVersion) == .eq) {
		diagnostics = undefined;
		return .{.ok = std.zon.parse.fromSlice(ConfigType, .{
			.gpa = arena,
			.arena = arena,
			.source = source,
			.diagnostics = &diagnostics,
		}) catch |err| switch (err) {
			error.OutOfMemory => return err,
			error.ParseZon => {
				diagnostics.log(sub_path);
				return err;
			},
		}};
	}

	return try ConfigType.migrate(arena, source, fileVersion, currentVersion);
}

pub fn writeAtomic(dir: Dir, io: Io, sub_path: []const u8, data: []const u8) WriteAtomicError!void {
	var atomic_file = try dir.createFileAtomic(io, sub_path, .{.replace = true});
	defer atomic_file.deinit(io);

	try atomic_file.file.writeStreamingAll(io, data);
	try atomic_file.replace(io);
}

pub fn openInFileManager(self: Files, io: Io, gpa: Allocator, sub_path: []const u8) void {
	if (!std.process.can_spawn) return;

	const path = Dir.path.join(gpa, &.{self.root_path, sub_path}) catch |err| {
		std.log.err("Could not build path to open: {s}", .{@errorName(err)});
		return;
	};
	defer gpa.free(path);

	if (builtin.target.os.tag == .windows) {
		std.mem.replaceScalar(u8, path, '/', '\\');
	}

	const argv: []const []const u8 = switch (builtin.target.os.tag) {
		.windows => &.{"explorer", path},
		.macos => &.{"open", path},
		else => &.{"xdg-open", path},
	};
	var child = std.process.spawn(io, .{
		.argv = argv,
		.stdin = .ignore,
		.stdout = .ignore,
		.stderr = .ignore,
	}) catch |err| {
		std.log.err("Could not open file manager: {s}", .{@errorName(err)});
		return;
	};
	defer child.kill(io);
	_ = child.wait(io) catch |err| {
		std.log.err("Could not wait for file manager process: {s}", .{@errorName(err)});
	};
}
