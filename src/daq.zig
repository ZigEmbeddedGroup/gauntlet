const microzig = @import("microzig");
const rp2xxx = microzig.hal;
const time = rp2xxx.time;
const rtt = microzig.cpu.rtt;

const std = @import("std");

const DebugProbe = @import("DebugProbe.zig");

pub const panic = microzig.panic;
pub const std_options = microzig.std_options(.{
    .logFn = log,
    .log_level = .debug,
});

const rtt_instance = rtt.RTT(.{
    .up_channels = &.{
        .{ .name = "Terminal", .buffer_size = 1024, .mode = .block_if_full },
    },
});
var rtt_logger: ?rtt_instance.Writer = null;

pub fn log(
    comptime level: std.log.Level,
    comptime scope: @TypeOf(.EnumLiteral),
    comptime format: []const u8,
    args: anytype,
) void {
    const level_prefix = comptime "[{}.{:0>6}] " ++ level.asText();
    const prefix = comptime level_prefix ++ switch (scope) {
        .default => ": ",
        else => " (" ++ @tagName(scope) ++ "): ",
    };
    if (rtt_logger) |*writer| {
        const current_time = time.get_time_since_boot();
        const seconds = current_time.to_us() / std.time.us_per_s;
        const microseconds = current_time.to_us() % std.time.us_per_s;
        writer.interface.print(prefix ++ format ++ "\r\n", .{ seconds, microseconds } ++ args) catch {};
        // Don't forget to flush! This never returns an error with how the Writer interface is implemented
        // so unreachable is appropriate here.
        writer.interface.flush() catch unreachable;
    }
}

comptime {
    _ = microzig.export_startup();
}

pub const microzig_options: microzig.Options = .{
    .interrupts = @import("interrupts.zig").interrupts,
    .breakpoint_in_panic = true,
};

const pin_config: rp2xxx.pins.GlobalConfiguration = .{
    .GPIO1 = .{
        .name = "dut_run",
        .pull = .up,
        .direction = .out,
    },
    .GPIO2 = .{
        .name = "dut_swclk",
        .function = .PIO0,
    },
    .GPIO3 = .{
        .name = "dut_swdio",
        .function = .PIO0,
        .pull = .up,
    },

    .GPIO25 = .{
        .name = "led",
        .direction = .out,
    },
};

// Debugger can set a breakpoint here
noinline fn rtt_initialized() void {
    asm volatile ("");
}

pub noinline fn main() !void {
    const pins = pin_config.apply();
    rp2xxx.gpio.num(3).set_pull(.up);
    const pio = rp2xxx.pio.num(0);
    const sm: rp2xxx.pio.StateMachine = .sm0;

    rtt_instance.init();
    rtt_initialized();
    rtt_logger = rtt_instance.writer(0, &.{});

    std.log.info("\n-=========- STARTING ANEW -=========-", .{});

    const debug_pins: []const rp2xxx.gpio.Pin = &.{
        @fromBackingInt(4),
        @fromBackingInt(5),
        @fromBackingInt(6),
        @fromBackingInt(7),
    };

    for (debug_pins) |pin| {
        pin.set_function(.sio);
        pin.set_direction(.out);
        pin.put(0);
    }

    var probe: DebugProbe = try .init(&rp2xxx.clock_config, .{
        .pio_inst = pio,
        .sm_inst = sm,
        .pins = .{
            .run = pins.dut_run,
            .swdio = pins.dut_swdio,
            .swclk = pins.dut_swclk,
        },
        //.debug_pins = debug_pins,
    });
    defer probe.deinit();

    probe.start();
    const dpidr = try probe.target_select(.{
        .target = .rp2040_core0,
        .activation_code = .coresight_sw_dp,
    });

    const ctrl_stat = try probe.read_dp_register(.ctrl_stat);
    std.log.info("CTRL/STAT: 0x{X} {}", .{ @as(u32, @bitCast(ctrl_stat)), ctrl_stat });

    try probe.powerup();

    //const ctrl_stat = try probe.read_dp_register(.ctrl_stat);
    std.log.info("DPIDR: 0x{X} {}", .{ @as(u32, @bitCast(dpidr)), dpidr });
    //std.log.info("Before clearing:", .{});

    const mem_ap = try probe.get_lone_mem_ap();
    std.log.info("got mem_ap: {}", .{mem_ap});

    var csw = try probe.mem_ap_csw(mem_ap);
    std.log.info("CSW: {}", .{csw});
    csw.size = .word;
    try probe.mem_ap_csw_set(mem_ap, csw);

    const tar = try probe.mem_ap_tar(mem_ap);
    std.log.info("TAR: 0x{X}", .{tar});

    const cfg = try probe.mem_ap_cfg(mem_ap);
    std.log.info("CFG: {}", .{cfg});

    const root_component = try probe.mem_ap_root_component(mem_ap);
    try probe.recursive_rom_table_scan(root_component);

    while (true) {
        pins.led.toggle();
        time.sleep_ms(100);
    }
}

test "asdf" {
    try std.testing.expect(false);
}
