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

    const defmt_dep = b.dependency("defmt", .{});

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

    const pin_mapper_run = b.addRunArtifact(pin_mapper);
    const pin_map_step = b.step("pin-map", "");
    pin_map_step.dependOn(&pin_mapper_run.step);

    const daq = mb.add_firmware(.{
        .name = "daq",
        .target = mb.ports.rp2xxx.boards.raspberrypi.pico,
        .optimize = .ReleaseSafe,
        .root_source_file = b.path("src/daq.zig"),
    });

    mb.install_firmware(daq, .{ .format = .elf });

    const dut_mod = b.addModule("gauntlet", .{
        .root_source_file = b.path("src/gauntlet.zig"),
    });

    const rp2040_tests = mb.add_firmware(.{
        .name = "rp2040_tests",
        // TODO: create board target for test board. It's not clear how to set
        // up the boot2 thing on a new board definition
        //
        // Remember about ram image at some point
        .target = mb.ports.rp2xxx.boards.raspberrypi.pico,
        .optimize = .ReleaseSafe,
        .root_source_file = b.path("src/rp2040_tests.zig"),
        .imports = &.{
            .{ .name = "defmt", .module = defmt_dep.module("defmt") },
        },
    });
    dut_mod.addImport("microzig", rp2040_tests.core_mod);
    rp2040_tests.exe.root_module.addImport("gauntlet", dut_mod);

    mb.install_firmware(rp2040_tests, .{});
    mb.install_firmware(rp2040_tests, .{ .format = .elf });
}
