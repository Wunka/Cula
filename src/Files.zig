const std = @import("std");
const builtin = @import("builtin");
const Allocator = std.mem.Allocator;
const Io = std.Io;
const Dir = Io.Dir;
const File = Io.File;

const Files = @This();

pub const InitError = Allocator.Error || Dir.CreateDirPathOpenError;
pub const WriteAtomicError = Dir.CreateFileAtomicError || File.Writer.Error || File.Atomic.ReplaceError;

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
	return initOwned(io, root_path);
}

pub fn initAt(io: Io, gpa: Allocator, path: []const u8) InitError!Files {
	const root_path = try gpa.dupe(u8, path);
	errdefer gpa.free(root_path);
	return initOwned(io, root_path);
}

fn initOwned(io: Io, root_path: []u8) Dir.CreateDirPathOpenError!Files {
	const root = try Dir.cwd().createDirPathOpen(io, root_path, .{});
	return .{
		.root = root,
		.root_path = root_path,
	};
}

pub fn deinit(self: *Files, io: Io, gpa: Allocator) void {
	self.root.close(io);
	gpa.free(self.root_path);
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
