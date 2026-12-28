const Io = @import("std").Io;
const Dir = Io.Dir;

pub fn getProfileDir(io: Io, root: Dir) Dir.CreateDirPathOpenError!Dir {
	return root.createDirPathOpen(io, "profiles", .{.open_options = .{.iterate = true}});
}
