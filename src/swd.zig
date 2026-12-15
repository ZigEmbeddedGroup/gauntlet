//! Serial Wire Debug Port
pub const Ack = enum(u3) {
    success = 0b001,
    wait = 0b010,
    fault = 0b100,
    _,
};

pub const PacketRequest = packed struct(u8) {
    start: u1 = 1,
    /// Called APnDP in the spec
    port: Port,

    /// RnW in the spec
    access: Access,

    addr: enum(u2) {
        _,

        pub fn from(addr: u4) @This() {
            return @fromBackingInt(@truncate(addr >> 2));
        }
    },
    parity: u1,
    stop: u1 = 0,
    park: u1 = 1,

    pub const Port = enum(u1) {
        /// Debug Port
        dp = 0,
        /// Access Port
        ap = 1,
    };

    pub const Access = enum(u1) {
        write = 0,
        read = 1,
    };

    pub fn from_register(comptime r: dp.Register, comptime version: dp.Version) PacketRequest {
        const ent = comptime r.entry(version).?;
        if (ent.access == .write_only)
            @compileError(std.fmt.comptimePrint("{f} is write only.", .{r}));

        return .from(.read, .dp, ent.addr);
    }

    pub fn from(access: Access, port: Port, addr: u4) PacketRequest {
        var ret: PacketRequest = .{
            .port = port,
            .access = access,
            .addr = .from(addr),
            .parity = 0,
        };

        if (@popCount(@backingInt(ret)) % 2 != 0)
            ret.parity = 1;

        return ret;
    }
};

// TODO: update the following to v2

pub const AbortRegister = packed struct(u32) {
    /// Write 1 to generate a DAP abort. This aborts the current AP
    /// transaction. Do this only if the debugger has received WAIT
    /// responses over an extended period.
    DAPABORT: u1,
    /// Write 1 to clear the STICKYCMP sticky compare flag.
    STKCMPCLR: u1,
    /// Write 1 to clear the STICKYERR sticky compare flag.
    STKERRCLR: u1,
    /// Write 1 to clear the WDATAERR write data error flag.
    WDERRCLR: u1,
    /// Write 1 to clear the STICKYORUN overrun error flag.
    ORUNERRCLR: u1,
    _reserved: u27 = 0, // TODO: validate that sbz means zeroed out
};

pub const IdcodeRegister = packed struct(u32) {
    _always_one: u1,
    /// JEDEC Designer ID, designer of the ADI implementation.
    DESIGNER: enum(u11) {
        arm_limited = 0x23B,
        _,
    },
    /// Part number for this DP, provided by the designer of the
    /// implementation.
    PARTNO: enum(u16) {
        arm_jtag_dp = 0xBA00,
        arm_swd_dp = 0xBA01,
        _,
    },
    /// Version code, the meaning is implemenation defined.
    version: u4,
};

pub const ReadBufferRegister = u32;

pub const WireControlRegister = packed struct(u32) {
    /// Defines the prescaler for generating the clock used to oversample
    /// the SWD interface in async mode. The power-on reset value of this
    /// field is implementation defined.
    PRESCALER: u3,
    _reserved0: u3,
    /// Selects or indicates the operating mode for the wire connection to
    /// the DP. The power-on reset value of this field is implementation
    /// defined.
    WIREMODE: enum(u2) {
        asynchronous,
        synchronous,
        _,
    },
    /// Turnaround tri-state period. After a power-on reset this field is 0.
    TURNAROUND: enum(u2) {
        @"1 data period",
        @"2 data periods",
        @"3 data periods",
        @"4 data periods",
    },
    _reserved1: u21,
};

pub const ReadResendRegister = u32;

const dp = @import("dp.zig");
const std = @import("std");
