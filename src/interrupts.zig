const microzig = @import("microzig");
const std = @import("std");

pub const interrupts: microzig.InterruptOptions = .{
    .HardFault = fault("HardFault"),
};

fn fault(comptime name: []const u8) microzig.interrupt.Handler {
    return .{ .c = struct {
        fn func() callconv(.c) void {
            std.log.err("fault interrupt: {s}", .{name});
            @breakpoint();
            @panic("unhandled");
        }
    }.func };
}
