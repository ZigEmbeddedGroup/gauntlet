const std = @import("std");
const rp2040 = @import("rp2040.zig");

const main_pins = rp2040.available_pins.main;
const secondary_pins = rp2040.available_pins.secondary;
const dut_pins = rp2040.available_pins.dut;

const total_daq_pins = main_pins.count + secondary_pins.count;

const DAQ_Chip = enum(u1) {
    main,
    secondary,
};

const PinEntry = struct {
    chip: DAQ_Chip,
    num: u8,
    functions: [10]?rp2040.Function,
};

const daq_pins = blk: {
    var ret: [total_daq_pins]PinEntry = undefined;
    var pos: usize = 0;
    for (main_pins.start..main_pins.end()) |i| {
        ret[pos] = .{ .chip = .main, .num = i, .functions = rp2040.pin_functions[i] };
        pos += 1;
    }

    for (secondary_pins.start..secondary_pins.end()) |i| {
        ret[pos] = .{ .chip = .secondary, .num = i, .functions = rp2040.pin_functions[i] };
        pos += 1;
    }

    break :blk ret;
};

const FunctionCategory = enum {
    SPI_CSn,
    SPI_RX,
    SPI_SCK,
    SPI_TX,
    CLOCK_GPIN,
    CLOCK_GPOUT,
    I2C_SCL,
    I2C_SDA,
    PIO,
    PWM,
    SIO,
    UART_CTS,
    UART_RTS,
    UART_RX,
    UART_TX,
    USB_PWR,
    ADC,

    fn matches(fc: FunctionCategory, f: rp2040.Function) bool {
        return switch (f) {
            .SPI0_CSn => fc == .SPI_CSn,
            .SPI0_RX => fc == .SPI_RX,
            .SPI0_SCK => fc == .SPI_SCK,
            .SPI0_TX => fc == .SPI_TX,
            .SPI1_CSn => fc == .SPI_CSn,
            .SPI1_RX => fc == .SPI_RX,
            .SPI1_SCK => fc == .SPI_SCK,
            .SPI1_TX => fc == .SPI_TX,
            .CLOCK_GPIN0 => fc == .CLOCK_GPIN,
            .CLOCK_GPIN1 => fc == .CLOCK_GPIN,
            .CLOCK_GPOUT0 => fc == .CLOCK_GPOUT,
            .CLOCK_GPOUT1 => fc == .CLOCK_GPOUT,
            .CLOCK_GPOUT2 => fc == .CLOCK_GPOUT,
            .CLOCK_GPOUT3 => fc == .CLOCK_GPOUT,
            .I2C0_SCL => fc == .I2C_SCL,
            .I2C0_SDA => fc == .I2C_SDA,
            .I2C1_SCL => fc == .I2C_SCL,
            .I2C1_SDA => fc == .I2C_SDA,
            .PIO0 => fc == .PIO,
            .PIO1 => fc == .PIO,
            .PWM0_A => fc == .PWM,
            .PWM0_B => fc == .PWM,
            .PWM1_A => fc == .PWM,
            .PWM1_B => fc == .PWM,
            .PWM2_A => fc == .PWM,
            .PWM2_B => fc == .PWM,
            .PWM3_A => fc == .PWM,
            .PWM3_B => fc == .PWM,
            .PWM4_A => fc == .PWM,
            .PWM4_B => fc == .PWM,
            .PWM5_A => fc == .PWM,
            .PWM5_B => fc == .PWM,
            .PWM6_A => fc == .PWM,
            .PWM6_B => fc == .PWM,
            .PWM7_A => fc == .PWM,
            .PWM7_B => fc == .PWM,
            .SIO => fc == .SIO,
            .UART0_CTS => fc == .UART_CTS,
            .UART0_RTS => fc == .UART_RTS,
            .UART0_RX => fc == .UART_RX,
            .UART0_TX => fc == .UART_TX,
            .UART1_CTS => fc == .UART_CTS,
            .UART1_RTS => fc == .UART_RTS,
            .UART1_RX => fc == .UART_RX,
            .UART1_TX => fc == .UART_TX,
            .USB_OVCUR_DET => fc == .USB_PWR,
            .USB_VBUS_DET => fc == .USB_PWR,
            .USB_VBUS_EN => fc == .USB_PWR,
            .ADC => fc == .ADC,
        };
    }
};

fn has(pin_funcs: []const ?rp2040.Function, func_set: []const FunctionCategory) bool {
    return outer: for (pin_funcs) |pin_func| {
        for (func_set) |entry| {
            if (entry.matches(pin_func orelse continue))
                break :outer true;
        }
    } else false;
}

const function_handled = blk: {
    @setEvalBranchQuota(30000);
    const ti = @typeInfo(rp2040.Function).@"enum";
    var ret: [ti.field_names.len][rp2040.pin_functions.len]bool = undefined;
    for (ti.field_names, 0..) |field_name, i| {
        for (rp2040.pin_functions, 0..) |pin_func, j| {
            ret[i][j] = switch (@field(rp2040.Function, field_name)) {
                .SIO => true,
                .SPI0_CSn, .SPI1_CSn => has(&pin_func, &.{.SPI_CSn}),
                .SPI0_RX, .SPI1_RX => has(&pin_func, &.{.SPI_TX}),
                .SPI0_SCK, .SPI1_SCK => has(&pin_func, &.{.SPI_SCK}),
                .SPI0_TX, .SPI1_TX => has(&pin_func, &.{.SPI_RX}),
                .CLOCK_GPIN0, .CLOCK_GPIN1 => has(&pin_func, &.{ .CLOCK_GPOUT, .PWM }),
                .CLOCK_GPOUT0, .CLOCK_GPOUT1, .CLOCK_GPOUT2, .CLOCK_GPOUT3 => has(&pin_func, &.{ .CLOCK_GPIN, .PWM }),
                .I2C0_SDA, .I2C1_SDA => has(&pin_func, &.{.I2C_SDA}),
                .I2C0_SCL, .I2C1_SCL => has(&pin_func, &.{.I2C_SCL}),
                .PIO0, .PIO1 => true,
                .PWM0_A,
                .PWM0_B,
                .PWM1_A,
                .PWM1_B,
                .PWM2_A,
                .PWM2_B,
                .PWM3_A,
                .PWM3_B,
                .PWM4_A,
                .PWM4_B,
                .PWM5_A,
                .PWM5_B,
                .PWM6_A,
                .PWM6_B,
                .PWM7_A,
                .PWM7_B,
                => has(&pin_func, &.{.PWM}),
                .UART0_CTS, .UART1_CTS => has(&pin_func, &.{.UART_RTS}),
                .UART0_RTS, .UART1_RTS => has(&pin_func, &.{.UART_CTS}),
                .UART0_RX, .UART1_RX => has(&pin_func, &.{.UART_TX}),
                .UART0_TX, .UART1_TX => has(&pin_func, &.{.UART_RX}),
                .USB_OVCUR_DET => true,
                .USB_VBUS_DET => true,
                .USB_VBUS_EN => true,
                .ADC => true,
            };
        }
    }

    break :blk ret;
};

pub fn main(init: std.process.Init) !void {
    _ = init;
    for (daq_pins) |pin|
        std.log.info("{}", .{pin});

    for (dut_pins.start..dut_pins.end()) |dut_pin| {
        for (daq_pins) |daq_pin| {
            var mask: @Vector(10, bool) = undefined;
            inline for (rp2040.pin_functions[dut_pin], 0..) |pin_func, i| {
                mask[i] = if (pin_func) |pf| function_handled[@backingInt(pf)][daq_pin.num] else true;
            }

            if (@reduce(.And, mask)) {
                std.log.info("dut pin: {}", .{dut_pin});
            }
        }
    }
}
