//! Debug Port
pub const ActivationCode = enum {
    jtag_serial,
    coresight_sw_dp,
    coresight_jtag_dp,

    pub fn bits(ac: ActivationCode) u8 {
        return switch (ac) {
            .jtag_serial => 12,
            .coresight_sw_dp,
            .coresight_jtag_dp,
            => 8,
        };
    }

    /// This value is masked by the number of bits. These bits are sent LSBit
    /// first.
    pub fn value(ac: ActivationCode) u32 {
        return switch (ac) {
            .jtag_serial => 0b0000_0000_0000,
            .coresight_sw_dp => 0b0001_1010,
            .coresight_jtag_dp => 0b0000_1010,
        };
    }
};
pub const Version = enum {
    v0,
    v1,
    v2,
};

pub const Register = enum {
    dpidr,
    ctrl_stat,
    dlcr,
    targetid,
    targetsel,
    dlpidr,
    eventstat,
    select,
    rdbuff,
    abort,

    pub fn entry(r: Register, version: Version) ?RegisterEntryValue {
        const registers: []const RegisterEntry = switch (version) {
            .v0 => tables.v0.registers,
            .v1 => tables.v1.registers,
            .v2 => tables.v2.registers,
        };

        return for (registers) |e| {
            if (e[2] == r)
                break .{
                    .addr = e[0],
                    .bank_select = e[1],
                    .access = e[3],
                };
        } else null;
    }

    pub fn Type(comptime r: Register) type {
        return switch (r) {
            .dpidr => IdentificationRegister,
            .ctrl_stat => ControlStatusRegister,
            .rdbuff => u32,
            .select => SelectRegister,
            .abort => AbortRegister,
            .targetsel => u32,
            else => void,
        };
    }

    pub fn spec_name(r: Register) []const u8 {
        return switch (r) {
            .dpidr => "DPIDR",
            .ctrl_stat => "CTRL/STAT",
            .dlcr => "DLCR",
            .targetid => "TARGETID",
            .targetsel => "TARGETSEL",
            .dlpidr => "DLPIDR",
            .eventstat => "EVENTSTAT",
            .select => "SELECT",
            .rdbuff => "RDBUFF",
            .abort => "ABORT",
        };
    }

    pub fn format(r: Register, w: *std.Io.Writer) !void {
        try w.print("{s}", .{r.spec_name()});
    }

    pub fn needs_select(comptime r: Register, comptime version: Version) bool {
        const ent = r.entry(version).?;
        return switch (ent.bank_select) {
            .dont_care => false,
            else => true,
        };
    }
};

pub const RegisterDefined = enum {
    defined,
    data_link_defined,
    reserved,
    unpredictable,
};

pub const BankSelect = enum(u5) {
    dont_care = 0b11111,
    _,

    pub fn num(n: u4) BankSelect {
        return @fromBackingInt(n);
    }
};

pub const Access = enum {
    read_only,
    write_only,
    read_write,
};

// The address is a u4 instead of a u2 here, because the spec treats it as
// a 4-bit number where we only use the two most significant bits. Kinda
// dumb, but I'm continuing this so that it's as close to the spec as
// possible for easier review.
pub const Address = u4;

// NOTE: If the bit fiels layouts change by version, it might make sense to
// include a type in each entry
pub const RegisterEntry = struct { u4, BankSelect, Register, Access };

// This is what you get when you look up a register in one of the tables,
// we don't report the key, which the user should already have.
pub const RegisterEntryValue = struct {
    addr: u4,
    bank_select: BankSelect,
    access: Access,
};

/// Tables of data from the spec
pub const tables = struct {
    pub const v0 = struct {
        pub const registers: []const RegisterEntry = &.{
            .{ 0x4, .dont_care, .ctrl_stat, .read_write },
            .{ 0x8, .dont_care, .select, .read_write },
            .{ 0xC, .dont_care, .rdbuff, .read_only },
        };
    };

    pub const v1 = struct {
        pub const registers: []const RegisterEntry = &.{
            .{ 0x0, .dont_care, .dpidr, .read_only },
            .{ 0x4, .num(0x0), .ctrl_stat, .read_write },
            .{ 0x4, .num(0x1), .dlcr, .read_write },
            .{ 0x8, .dont_care, .select, .write_only },
            .{ 0xC, .dont_care, .rdbuff, .read_only },
        };
    };

    pub const v2 = struct {
        pub const registers: []const RegisterEntry = &.{
            .{ 0x0, .dont_care, .dpidr, .read_only },
            .{ 0x4, .num(0x0), .ctrl_stat, .read_write },
            .{ 0x4, .num(0x1), .dlcr, .read_write },
            .{ 0x4, .num(0x2), .targetid, .read_write },
            .{ 0x4, .num(0x3), .dlpidr, .read_write },
            .{ 0x4, .num(0x4), .dlcr, .read_write },
            .{ 0x8, .dont_care, .select, .write_only },
            .{ 0xC, .dont_care, .rdbuff, .read_only },

            // Supposedly data link defined
            .{ 0x0, .dont_care, .abort, .write_only },
            .{ 0xC, .dont_care, .targetsel, .write_only },
        };
    };
};

pub const IdentificationRegister = packed struct(u32) {
    rao: u1,
    designer: u11,
    version: u4,
    min: u1,
    _reserved: u3,
    partno: u8,
    revision: u4,
};

pub const TransactionMode = enum(u2) {
    normal,
    pushed_verify,
    pushed_compare,
    _,
};

pub const ControlStatusRegister = packed struct(u32) {
    /// This bit is set to  1 to enable overrun detection. After a power-on
    /// reset this bit is 0.
    ///
    /// ORUNDETECT in spec
    overrun_detect_enable: bool,
    /// If overrun detection is enabled, this bit is set to 1 when overrun
    /// occurs. After a power-on reset this bit is 0.
    ///
    /// STICKYORUN in spec
    sticky_overrun: bool,
    /// This field sets the transfer mode for AP operations. After a
    /// power-on reset the value of this field is UNPREDICTABLE.
    ///
    /// TRNMODE in spec
    txn_mode: TransactionMode,
    /// This bit is set to 1 when a match occurs on a pushed compare or
    /// pushed verify operation. After a power-on reset this bit is 0.
    ///
    /// STICKYCMP in spec
    sticky_cmp: bool,
    /// This bit is set to 1 if an error is returned by an AP transaction.
    /// After a power-on reset this bit is 0.
    ///
    /// STICKYERR in spec
    sticky_err: bool,
    /// This bit is set to 1 if the response to the previous AP or RDBUFF
    /// read was OK. It is cleared if the response was not OK.
    ///
    /// After a power-on reset this bit is 0.
    ///
    /// READOK in spec
    read_ok: bool,
    /// This bit is set to 1 if a write data error occurs. This happens if:
    ///
    /// - There is a parity or framing error on the data phase of a write
    /// - A write that has been accepted by the DP is then discarded without
    ///   being submitted to the AP.
    ///
    /// This bit can only be cleared by writing a 1 to WDERRCLR field in the
    /// ABORT register.
    ///
    /// After a power-on reset this bit is 0.
    ///
    /// WDATAERR in spec
    write_data_error: bool,
    /// Indicates the bytes to be masked in pushed compare and pushed verify
    /// operations. The power-on reset value of this field is UNPREDICTABLE.
    ///
    /// MASKLANE in spec
    mask_lane: u4,
    /// Transaction counter. The power-on reset value of this field is
    /// UNPREDICTABLE.
    ///
    /// TRNCNT in spec
    txn_count: u12,
    _reserved: u2 = 0,
    /// Debug reset request. After a power-on reset this bit is 0.
    ///
    /// CDBGRSTREQ in spec
    dbg_reset_req: bool,
    /// Debug reset acknowledge.
    ///
    /// CDBGRSTACK in spec
    dbg_reset_ack: bool,
    /// Debug power-up request. After a power-on reset this bit is 0.
    ///
    /// CDBGPWRUPREQ in spec
    dbg_powerup_req: bool,
    /// Debug power-up acknowledge.
    ///
    /// CDBGPWRUPACK in spec
    dbg_powerup_ack: bool,
    /// System power-up request. After a power-on reset this bit is 0.
    ///
    /// CSYSPWRUPREQ in spec
    sys_powerup_req: bool,
    /// System power-up acknowledge.
    ///
    /// CSYSPWRUPACK in spec
    sys_powerup_ack: bool,
};

pub const SelectRegister = packed struct(u32) {
    dp_banksel: u4,
    ap_banksel: u4,
    _reserved: u16 = 0,
    ap_sel: u8,
};

pub const AbortRegister = packed struct(u32) {
    dap_abort: bool = false,
    sticky_cmp_clear: bool = false,
    sticky_err_clear: bool = false,
    write_err_clear: bool = false,
    sticky_overrun_clear: bool = false,
    padding: u27 = 0,
};

pub const swd = @import("swd.zig");
const std = @import("std");
const assert = std.debug.assert;
