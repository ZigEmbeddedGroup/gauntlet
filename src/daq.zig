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
        .{ .name = "Terminal", .buffer_size = 4096, .mode = .block_if_full },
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
    .GPIO0 = .{ .name = "sec_run", .pull = .up, .direction = .out },
    .GPIO1 = .{ .name = "sec_swclk", .function = .PIO0 },
    .GPIO2 = .{ .name = "sec_swdio", .function = .PIO0, .pull = .up },
    .GPIO3 = .{ .name = "dut_pwr", .direction = .out },
    .GPIO4 = .{ .name = "dut_run", .function = .PIO0 },
    .GPIO5 = .{ .name = "dut_swclk", .function = .PIO0 },
    .GPIO6 = .{ .name = "dut_swdio", .function = .PIO0, .pull = .up },
    .GPIO25 = .{ .name = "led", .direction = .out },
};

// Debugger can set a breakpoint here
noinline fn rtt_initialized() void {
    asm volatile ("");
}

pub noinline fn main() !void {
    const pins = pin_config.apply();
    const pio = rp2xxx.pio.num(0);
    const dut_sm: rp2xxx.pio.StateMachine = .sm0;
    const sec_sm: rp2xxx.pio.StateMachine = .sm1;

    rtt_instance.init();
    rtt_initialized();
    rtt_logger = rtt_instance.writer(0, &.{});

    std.log.info("\n-=========- STARTING ANEW -=========-", .{});

    var dut_probe: DebugProbe = try .init(&rp2xxx.clock_config, .{
        .name = "DUT",
        .pio = pio,
        .sm = dut_sm,
        .pins = .{
            .run = pins.dut_run,
            .swdio = pins.dut_swdio,
            .swclk = pins.dut_swclk,
        },
    });
    defer dut_probe.deinit();

    var sec_probe: DebugProbe = try .init(&rp2xxx.clock_config, .{
        .name = "SEC",
        .pio = pio,
        .sm = sec_sm,
        .pins = .{
            .run = pins.sec_run,
            .swdio = pins.sec_swdio,
            .swclk = pins.sec_swclk,
        },
    });
    defer sec_probe.deinit();

    dut_probe.start();
    const dut_dpidr = try dut_probe.target_select(.{
        .target = .rp2040_core0,
        .activation_code = .coresight_sw_dp,
    });

    sec_probe.start();
    const sec_dpidr = try sec_probe.target_select(.{
        .target = .rp2040_core0,
        .activation_code = .coresight_sw_dp,
    });

    // TODO: These things can actually be done asynchronously! Async in code,
    // concurrent in execution?
    const dut_ctrl_stat = try dut_probe.read_dp_register(.ctrl_stat);
    std.log.info("DUT CTRL/STAT: 0x{X} {}", .{ @as(u32, @bitCast(dut_ctrl_stat)), dut_ctrl_stat });

    const sec_ctrl_stat = try sec_probe.read_dp_register(.ctrl_stat);
    std.log.info("SEC CTRL/STAT: 0x{X} {}", .{ @as(u32, @bitCast(sec_ctrl_stat)), sec_ctrl_stat });

    try dut_probe.powerup();
    try sec_probe.powerup();

    //const ctrl_stat = try probe.read_dp_register(.ctrl_stat);
    std.log.info("DUT DPIDR: 0x{X} {}", .{ @as(u32, @bitCast(dut_dpidr)), dut_dpidr });
    std.log.info("SEC DPIDR: 0x{X} {}", .{ @as(u32, @bitCast(sec_dpidr)), sec_dpidr });
    std.log.info("Before clearing:", .{});

    const mem_ap = try dut_probe.get_lone_mem_ap();
    std.log.info("got DUT mem_ap: {}", .{mem_ap});

    const sec_mem_ap = try dut_probe.get_lone_mem_ap();
    std.log.info("got SEC mem_ap: {}", .{sec_mem_ap});

    var csw = try dut_probe.mem_ap_csw(mem_ap);
    std.log.info("CSW: {}", .{csw});
    csw.size = .word;
    try dut_probe.mem_ap_csw_set(mem_ap, csw);

    const tar = try dut_probe.mem_ap_tar(mem_ap);
    std.log.info("TAR: 0x{X}", .{tar});

    const cfg = try dut_probe.mem_ap_cfg(mem_ap);
    std.log.info("CFG: {}", .{cfg});

    const root_component = try dut_probe.mem_ap_root_component(mem_ap);
    try dut_probe.recursive_rom_table_scan(root_component);

    while (true) {
        pins.led.toggle();
        time.sleep_ms(100);
    }
}

test "asdf" {
    try std.testing.expect(false);
}
