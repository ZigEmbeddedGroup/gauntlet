const std = @import("std");
const mz = @import("microzig");
const MicroBuild = mz.MicroBuild(.{
    .rp2xxx = true,
});

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const microzig_dep = b.dependency("microzig", .{});
    const mb = MicroBuild.init(b, microzig_dep) orelse return;

    const kicad = b.addModule("kicad", .{
        .root_source_file = b.path("src/kicad.zig"),
        .target = target,
        .optimize = optimize,
    });

    const backplane_generator = b.addExecutable(.{
        .name = "backplane_generator",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/backplane_generator.zig"),
            .imports = &.{
                .{ .name = "kicad", .module = kicad },
            },
            .target = target,
            .optimize = optimize,
        }),
    });
    b.installArtifact(backplane_generator);

    const pin_mapper = b.addExecutable(.{
        .name = "pin_mapper",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/pin_mapper.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    b.installArtifact(pin_mapper);

    const daq = mb.add_firmware(.{
        .name = "daq",
        .target = mb.ports.rp2xxx.boards.raspberrypi.pico,
        .optimize = .ReleaseSafe,
        .root_source_file = b.path("src/daq.zig"),
    });

    mb.install_firmware(daq, .{ .format = .elf });
}
