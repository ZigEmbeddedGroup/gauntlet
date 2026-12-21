const suites: []const gauntlet.TestSuite = &.{
    .{
        .name = "sio",
        .setup = gpio_pin_reset,
        .suites = &.{
            .{
                .name = "gpio",
                .suites = &.{
                    .{
                        .name = "pin",
                        .tests = &.{
                            .basic("pull", test_gpio_pin_pull),
                            // TODO:
                            //     - slew rate
                            //     - direction
                            //     - function
                            //     - drive strength
                            //     - put
                            //     - read
                            //     - toggle
                            //     - schmitt trigger

                        },
                    },
                    .{
                        .name = "mask",
                        .tests = &.{
                            .basic("pull", test_gpio_mask_pull),
                            // TODO:
                            //     - slew rate
                            //     - direction
                            //     - function
                            //     - drive strength
                            //     - put
                            //     - read
                            //     - toggle
                            //     - schmitt trigger
                        },
                    },
                },
                .tests = &.{
                    //  TODO: irq
                },
            },
        },
        .tests = &.{

            // CPUID
            // Spinlocks
            // Inter process mailboxes
            // Integer divider
            // Interpolator
            //   - lane operations
            //   - blend mode
            //   - clamp mode
            //   - example: linear interpolation use case
            //   - example: simple affine texture mapping
            //
        },
    },
    .{ .name = "pio", .tests = &.{} },
};

const gpio_pins: []const hal.gpio.Pin = &.{
    hal.gpio.num(12),
    hal.gpio.num(13),
    hal.gpio.num(14),
    hal.gpio.num(15),
    hal.gpio.num(16),
    hal.gpio.num(17),
    hal.gpio.num(18),
    hal.gpio.num(19),
};

const gpio_mask = hal.gpio.mask(0xFF000);

fn gpio_pin_reset(t: *gauntlet.TestCtx) !void {
    _ = t;
    for (gpio_pins) |pin| {
        pin.set_direction(.in);
        pin.set_function(.sio);
        //try t.request_gpio_floating(@backingInt(pin));
    }
}

// guidance for a test, if you need to reset state somehow, then you're on a
// another test.

fn test_gpio_pin_pull(t: *gauntlet.TestCtx) !void {
    const pin = gpio_pins[0];

    pin.set_pull(.down);
    try t.assert_eql(0, pin.read());
    pin.set_pull(.up);
    try t.assert_eql(1, pin.read());
}

fn test_gpio_mask_pull(t: *gauntlet.TestCtx) !void {
    gpio_mask.set_pull(.down);
    try t.assert_eql(0x00, gpio_mask.read());
    gpio_mask.set_pull(.up);
    try t.assert_eql(0xFF, gpio_mask.read());
}

pub fn main() void {
    var t: gauntlet.TestCtx = .init();
    t.run_tests(suites);
}

comptime {
    _ = microzig.export_startup();
}

const microzig = @import("microzig");
const hal = microzig.hal;
const board = microzig.board;

const gauntlet = @import("gauntlet");
