/// CLOCK_GPINx: General purpose clock inputs. Can be routed to a number of
/// internal clock domains.
///
/// CLOCK_GPOUTx: General purpose clock output. Can route internal clocks to
/// some of the GPIO outputs.
///
/// USB_x: USB Power control signals to/from the USB Controller
pub const Function = enum(u8) {
    SPI0_CSn,
    SPI0_RX,
    SPI0_SCK,
    SPI0_TX,
    SPI1_CSn,
    SPI1_RX,
    SPI1_SCK,
    SPI1_TX,
    CLOCK_GPIN0,
    CLOCK_GPIN1,
    CLOCK_GPOUT0,
    CLOCK_GPOUT1,
    CLOCK_GPOUT2,
    CLOCK_GPOUT3,
    I2C0_SCL,
    I2C0_SDA,
    I2C1_SCL,
    I2C1_SDA,
    PIO0,
    PIO1,
    PWM0_A,
    PWM0_B,
    PWM1_A,
    PWM1_B,
    PWM2_A,
    PWM2_B,
    PWM3_A,
    PWM3_B,
    PWM4_A,
    PWM4_B,
    PWM5_A,
    PWM5_B,
    PWM6_A,
    PWM6_B,
    PWM7_A,
    PWM7_B,
    SIO,
    UART0_CTS,
    UART0_RTS,
    UART0_RX,
    UART0_TX,
    UART1_CTS,
    UART1_RTS,
    UART1_RX,
    UART1_TX,
    USB_OVCUR_DET,
    USB_VBUS_DET,
    USB_VBUS_EN,
    ADC,
};

/// The last function, ADC is set differently from the other functions
pub const pin_functions: []const [10]?Function = &.{
    .{ .SPI0_RX, .UART0_TX, .I2C0_SDA, .PWM0_A, .SIO, .PIO0, .PIO1, null, .USB_OVCUR_DET, null },
    .{ .SPI0_CSn, .UART0_RX, .I2C0_SCL, .PWM0_B, .SIO, .PIO0, .PIO1, null, .USB_VBUS_DET, null },
    .{ .SPI0_SCK, .UART0_CTS, .I2C1_SDA, .PWM1_A, .SIO, .PIO0, .PIO1, null, .USB_VBUS_EN, null },
    .{ .SPI0_TX, .UART0_RTS, .I2C1_SCL, .PWM1_B, .SIO, .PIO0, .PIO1, null, .USB_OVCUR_DET, null },
    .{ .SPI0_RX, .UART1_TX, .I2C0_SDA, .PWM2_A, .SIO, .PIO0, .PIO1, null, .USB_VBUS_DET, null },
    .{ .SPI0_CSn, .UART1_RX, .I2C0_SCL, .PWM2_B, .SIO, .PIO0, .PIO1, null, .USB_VBUS_EN, null },
    .{ .SPI0_SCK, .UART1_CTS, .I2C1_SDA, .PWM3_A, .SIO, .PIO0, .PIO1, null, .USB_OVCUR_DET, null },
    .{ .SPI0_TX, .UART1_RTS, .I2C1_SCL, .PWM3_B, .SIO, .PIO0, .PIO1, null, .USB_VBUS_DET, null },
    .{ .SPI1_RX, .UART1_TX, .I2C0_SDA, .PWM4_A, .SIO, .PIO0, .PIO1, null, .USB_VBUS_EN, null },
    .{ .SPI1_CSn, .UART1_RX, .I2C0_SCL, .PWM4_B, .SIO, .PIO0, .PIO1, null, .USB_OVCUR_DET, null },
    .{ .SPI1_SCK, .UART1_CTS, .I2C1_SDA, .PWM5_A, .SIO, .PIO0, .PIO1, null, .USB_VBUS_DET, null },
    .{ .SPI1_TX, .UART1_RTS, .I2C1_SCL, .PWM5_B, .SIO, .PIO0, .PIO1, null, .USB_VBUS_EN, null },
    .{ .SPI1_RX, .UART0_TX, .I2C0_SDA, .PWM6_A, .SIO, .PIO0, .PIO1, null, .USB_OVCUR_DET, null },
    .{ .SPI1_CSn, .UART0_RX, .I2C0_SCL, .PWM6_B, .SIO, .PIO0, .PIO1, null, .USB_VBUS_DET, null },
    .{ .SPI1_SCK, .UART0_CTS, .I2C1_SDA, .PWM7_A, .SIO, .PIO0, .PIO1, null, .USB_VBUS_EN, null },
    .{ .SPI1_TX, .UART0_RTS, .I2C1_SCL, .PWM7_B, .SIO, .PIO0, .PIO1, null, .USB_OVCUR_DET, null },
    .{ .SPI0_RX, .UART0_TX, .I2C0_SDA, .PWM0_A, .SIO, .PIO0, .PIO1, null, .USB_VBUS_DET, null },
    .{ .SPI0_CSn, .UART0_RX, .I2C0_SCL, .PWM0_B, .SIO, .PIO0, .PIO1, null, .USB_VBUS_EN, null },
    .{ .SPI0_SCK, .UART0_CTS, .I2C1_SDA, .PWM1_A, .SIO, .PIO0, .PIO1, null, .USB_OVCUR_DET, null },
    .{ .SPI0_TX, .UART0_RTS, .I2C1_SCL, .PWM1_B, .SIO, .PIO0, .PIO1, null, .USB_VBUS_DET, null },
    .{ .SPI0_RX, .UART1_TX, .I2C0_SDA, .PWM2_A, .SIO, .PIO0, .PIO1, .CLOCK_GPIN0, .USB_VBUS_EN, null },
    .{ .SPI0_CSn, .UART1_RX, .I2C0_SCL, .PWM2_B, .SIO, .PIO0, .PIO1, .CLOCK_GPOUT0, .USB_OVCUR_DET, null },
    .{ .SPI0_SCK, .UART1_CTS, .I2C1_SDA, .PWM3_A, .SIO, .PIO0, .PIO1, .CLOCK_GPIN1, .USB_VBUS_DET, null },
    .{ .SPI0_TX, .UART1_RTS, .I2C1_SCL, .PWM3_B, .SIO, .PIO0, .PIO1, .CLOCK_GPOUT1, .USB_VBUS_EN, null },
    .{ .SPI1_RX, .UART1_TX, .I2C0_SDA, .PWM4_A, .SIO, .PIO0, .PIO1, .CLOCK_GPOUT2, .USB_OVCUR_DET, null },
    .{ .SPI1_CSn, .UART1_RX, .I2C0_SCL, .PWM4_B, .SIO, .PIO0, .PIO1, .CLOCK_GPOUT3, .USB_VBUS_DET, null },
    .{ .SPI1_SCK, .UART1_CTS, .I2C1_SDA, .PWM5_A, .SIO, .PIO0, .PIO1, null, .USB_VBUS_EN, .ADC },
    .{ .SPI1_TX, .UART1_RTS, .I2C1_SCL, .PWM5_B, .SIO, .PIO0, .PIO1, null, .USB_OVCUR_DET, .ADC },
    .{ .SPI1_RX, .UART0_TX, .I2C0_SDA, .PWM6_A, .SIO, .PIO0, .PIO1, null, .USB_VBUS_DET, .ADC },
    .{ .SPI1_CSn, .UART0_RX, .I2C0_SCL, .PWM6_B, .SIO, .PIO0, .PIO1, null, .USB_VBUS_EN, .ADC },
};

pub const PinRange = struct {
    start: usize,
    count: usize,

    pub fn end(r: *const PinRange) usize {
        return r.start + r.count;
    }
};

pub const available_pins = struct {
    pub const main: PinRange = .{ .start = 9, .count = 17 };
    pub const secondary: PinRange = .{ .start = 0, .count = 26 };
    pub const dut: PinRange = .{ .start = 0, .count = 30 };
};
