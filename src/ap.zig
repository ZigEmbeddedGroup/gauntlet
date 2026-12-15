//! Access Port

pub const AP = enum(u8) {
    _,
};

pub const IdentificationRegister = packed struct(u32) {
    type: u4,
    variant: u4,
    _reserved: u5,
    class: enum(u4) {
        no_defined_class = 0b0000,
        com = 0b0001,
        memory = 0b1000,
        _,
    },
    designer: u11,
    revision: u4,

    pub const ARM_AP = enum {
        jtag_connection,
        com_ap,
        amba_ahb3_bus,
        amba_apb2_or_apb3_bus,
        amba_axi3_or_axi4_bus,
        amba_ahb5_bus,
        amba_apb4_or_apb5_bus,
        amba_axi5_bus,
        amba_ahb5_with_enhanced_hprot,
    };

    pub fn arm_ap(idr: *const IdentificationRegister) ?ARM_AP {
        return switch (idr.class) {
            .no_defined_class => if (idr.type == 0) .jtag_connection else null,
            .com => if (idr.type == 0) .com_ap else null,
            .memory => switch (idr.type) {
                1 => .amba_ahb3_bus,
                2 => .amba_apb2_or_apb3_bus,
                4 => .amba_axi3_or_axi4_bus,
                5 => .amba_ahb5_bus,
                6 => .amba_apb4_or_apb5_bus,
                7 => .amba_axi5_bus,
                8 => .amba_ahb5_with_enhanced_hprot,
                else => null,
            },
            else => null,
        };
    }
};

pub const mem = @import("mem.zig");
