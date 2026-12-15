//! Memory Access Point (MEM-AP)
pub const MEM_AP = enum(u8) { _ };

pub const ControlStatusWordRegister = packed struct(u32) {
    size: enum(u3) {
        byte = 0,
        halfword = 1,
        word = 2,
        doubleword = 3,
        @"128-bits" = 4,
        @"256-bits" = 5,
        _,
    },
    _reserved: u1,
    addr_inc: enum(u2) {
        disabled = 0,
        single = 1,
        @"packed" = 2,
        _,
    },
    /// Whether transactions may be done through MEM AP
    device_en: bool,
    xfer_in_progress: bool,
    mode: enum(u4) {
        basic = 0,
        barrier = 1,
        _,
    },
    _reserved1: u11,
    secure_debug_access: bool,
    prot: u7,
    debug_software_access: bool,
};

pub const ConfigurationRegister = packed struct(u32) {
    endianess: enum(u1) {
        little = 0,
        big = 1,
    },
    long_address: bool,
    large_data: bool,
    _reserved: u29,
};

pub const DebugBaseAddressRegister = packed struct(u32) {
    debug_entry_present: bool,
    format: u1,
    _reserved: u10,
    base_addr: u20,

    pub fn addr(d: DebugBaseAddressRegister) u32 {
        return @as(u32, d.base_addr) << 12;
    }
};
