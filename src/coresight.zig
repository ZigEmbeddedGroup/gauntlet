//! CoreSight definitions
//!
//! https://documentation-service.arm.com/static/5f900a19f86e16515cdc041e
pub const Class = enum(u4) {
    generic_verification = 0x0,
    rom_table = 0x1,
    coresight = 0x9,
    peripheral_test_block = 0xB,
    generic_ip = 0xE,
    /// See Coresight Architecture Specification
    no_standardized_layout = 0xF,
    _,
};

pub const cidr_offset = 0xFF0;

pub const ROM_Entry = packed struct(u32) {
    present: bool,
    format: u1,
    power_id_valid: bool,
    _reserved: u1 = 0,
    power_id: u5,
    _reserved1: u3 = 0,
    offset: i20,

    pub const terminator: ROM_Entry = @fromBackingInt(0);

    pub fn addr(e: ROM_Entry, base_addr: u32) u32 {
        return base_addr +% (@as(u32, @intCast(@as(u20, @bitCast(e.offset)))) << 12);
    }
};

/// The default values for the preambles are expected values.
pub const ComponentIdentificationRegisters = struct {
    packed struct(u32) {
        preamble: u8 = 0x0D,
        _reserved: u24 = 0,
    },
    packed struct(u32) {
        preamble: u4 = 0x0,
        class: Class,
        _reserved: u24 = 0,
    },
    packed struct(u32) {
        preamble: u8 = 0x5,
        _reserved: u24 = 0,
    },
    packed struct(u32) {
        preamble: u8 = 0xB1,
        _reserved: u24 = 0,
    },
};

pub const pidr_low_offset = 0xFE0;
pub const PeripheralIdentificationRegistersLow = struct {
    packed struct(u32) {
        part_0: u8,
        _reserved: u24 = 0,
    },
    packed struct(u32) {
        part_1: u4,
        des_0: u4,
        _reserved: u24 = 0,
    },
    packed struct(u32) {
        des_1: u3,
        jedec: u1,
        revision: u4,
        _reserved: u24 = 0,
    },
    packed struct(u32) {
        cmod: u4,
        revand: u4,
        _reserved: u24 = 0,
    },
};

pub const pidr_high_offset = 0xFD0;
pub const PeripheralIdentificationRegistersHigh = struct {
    packed struct(u32) {
        des_2: u4,
        size: u4,
        _reserved: u24 = 0,
    },
    u32,
    u32,
    u32,
};

pub const JEP106_ID = packed struct(u7) {
    des_0: u4,
    des_1: u3,
};

pub const PartNumber = packed struct(u12) {
    part_0: u8,
    part_1: u4,
};

pub const JEDEC_Code = struct {
    jep106: JEP106_ID,
    continuation: u4,

    pub fn format(c: JEDEC_Code, w: *std.Io.Writer) !void {
        try w.print("{x}{x}", .{
            c.continuation,
            @backingInt(c.jep106),
        });
    }
};

const std = @import("std");
