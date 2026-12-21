name: []const u8,
pio: rp2xxx.pio.Pio,
sm: rp2xxx.pio.StateMachine,
program_offset: u5,
/// Keep track of values we can't read
scratch: struct {
    select: struct {
        dp_banksel: u4 = 0,
        /// Unknown at startup
        ap: ?struct {
            sel: u8,
            banksel: u4,
        } = null,
    } = .{},
} = .{},

const Command = enum {
    write,
    skip,
    turnaround,
    read,

    const Word = packed struct(u32) {
        bit_count: u8,
        dir: Direction,
        addr: u5,
        padding: u18 = 0,

        fn init(d: *const DebugProbe, cmd: Command, dir: Direction, bit_count: u8) Word {
            const addr = switch (cmd) {
                .write => d.program_offset + write_cmd,
                .skip => d.program_offset + get_next_cmd,
                .turnaround => d.program_offset + turnaround_cmd,
                .read => d.program_offset + read_cmd,
            };

            return .{
                .bit_count = bit_count -| 1,
                .dir = dir,
                .addr = addr,
            };
        }
    };

    const Direction = enum(u1) {
        in,
        out,
    };
};

pub const InitOptions = struct {
    name: []const u8,
    pio: rp2xxx.pio.Pio,
    sm: rp2xxx.pio.StateMachine,
    pins: Pins,
    default_swdclk_freq_khz: u32 = 1000,

    pub const Pins = struct {
        run: gpio.Pin,
        swdio: gpio.Pin,
        swclk: gpio.Pin,
    };
};

/// The pio and sm should be set statically, but the offset is loaded at runtime
/// therefore should be configured at runtime. Pins are expected to be
/// initialized for us.
pub fn init(
    clock_config: *const rp2xxx.clocks.config.Global,
    opts: InitOptions,
) !DebugProbe {
    const pio = opts.pio;
    const sm = opts.sm;

    // Pins must be contiguous
    if (@backingInt(opts.pins.swdio) != @backingInt(opts.pins.swclk) + 1)
        return error.NonContiguousPins;

    if (@backingInt(opts.pins.swclk) != @backingInt(opts.pins.run) + 1)
        return error.NonContiguousPins;

    const program_offset = try pio.add_program(program);
    const initial_pc = program_offset + get_next_cmd;
    try pio.sm_init(sm, initial_pc, .{
        .clkdiv = .from_float(125.0),
        .pin_mappings = .{
            .side_set = .single(opts.pins.swclk),
            .set = .single(opts.pins.swdio),
            .out = .single(opts.pins.swdio),
            .in_base = opts.pins.swdio,
        },
        .exec = .{
            .wrap = program_offset + program.wrap.?,
            .wrap_target = program_offset + program.wrap_target.?,
            .side_pindir = program.side_set.?.pindir,
            .side_set_optional = program.side_set.?.optional,
        },
    });

    return .from_loaded_program(clock_config, opts, program_offset);
}

fn from_loaded_program(
    clock_config: *const rp2xxx.clocks.config.Global,
    opts: InitOptions,
    program_offset: u5,
) !DebugProbe {
    try opts.pio.sm_set_pindir(opts.sm, opts.pins.swclk, 2, .out);

    const d: DebugProbe = .{
        .name = opts.name,
        .pio = opts.pio,
        .sm = opts.sm,
        .program_offset = program_offset,
    };

    d.set_swclk_freq_khz(clock_config, opts.default_swdclk_freq_khz);
    return d;
}

pub fn shared_program(
    clock_config: *const rp2xxx.clocks.config.Global,
    opts: InitOptions,
    other: *const DebugProbe,
) !DebugProbe {
    assert(opts.pio == other.pio, .{});
    assert(opts.sm != other.sm, .{});
    return .from_loaded_program(clock_config, opts, other.program_offset);
}

pub fn start(d: *const DebugProbe) void {
    d.pio.sm_set_enabled(d.sm, true);
}

pub fn stop(d: *const DebugProbe) void {
    d.pio.sm_set_enabled(d.sm, false);
}

pub fn read_ap_idr(d: *DebugProbe, apsel: ap.AP) !?ap.IdentificationRegister {
    const apbank: u4 = 0xF;
    _ = try d.read_ap_register(@backingInt(apsel), apbank, 0xC);
    const val = try d.read_dp_register(.rdbuff);

    if (val == 0)
        return null;

    // Maybe a power issue?
    if (val == 0xFFFFFFFF)
        return error.Protocol;

    return @bitCast(val);
}

pub const AP_Iterator = struct {
    d: *DebugProbe,
    next_idx: ?u8 = 0,

    pub const Entry = struct {
        num: ap.AP,
        idr: ap.IdentificationRegister,
    };

    /// On an error, the iterator points at the entry following the one that
    /// caused the error.
    pub fn next(it: *AP_Iterator) !?Entry {
        return while (true) {
            const next_idx = it.next_idx orelse break null;
            // Even if an error occurs, be ready to continue from the next.
            defer it.next_idx = if (next_idx == 255) null else next_idx + 1;
            const num: ap.AP = @fromBackingInt(next_idx);
            const idr = try it.d.read_ap_idr(num) orelse continue;
            break .{
                .num = num,
                .idr = idr,
            };
        } else null;
    }
};

pub fn ap_iterator(d: *DebugProbe) AP_Iterator {
    return .{ .d = d };
}

pub fn mem_ap_base(d: *DebugProbe, mem_ap: MEM_AP) !ap.mem.DebugBaseAddressRegister {
    return @fromBackingInt(try d.mem_ap_reg(mem_ap, 0xF8));
}

pub fn mem_ap_base2(d: *DebugProbe, mem_ap: MEM_AP) !u32 {
    return d.mem_ap_reg(mem_ap, 0xF0);
}

pub fn mem_ap_csw(d: *DebugProbe, mem_ap: MEM_AP) !ap.mem.ControlStatusWordRegister {
    return @fromBackingInt(try d.mem_ap_reg(mem_ap, 0x00));
}

pub fn mem_ap_csw_set(d: *DebugProbe, mem_ap: MEM_AP, value: ap.mem.ControlStatusWordRegister) !void {
    try d.write_ap_register(@backingInt(mem_ap), 0x0, 0x0, @backingInt(value));
}

pub fn mem_ap_tar(d: *DebugProbe, mem_ap: MEM_AP) !u32 {
    return d.mem_ap_reg(mem_ap, 0x04);
}

pub fn mem_ap_drw(d: *DebugProbe, mem_ap: MEM_AP) !u32 {
    return d.mem_ap_reg(mem_ap, 0x0C);
}

pub fn mem_ap_bd(d: *DebugProbe, mem_ap: MEM_AP, idx: u2) !u32 {
    return d.mem_ap_reg(mem_ap, 0x10 | @as(u8, idx) << 2);
}

pub fn mem_ap_cfg(d: *DebugProbe, mem_ap: MEM_AP) !ap.mem.ConfigurationRegister {
    return @fromBackingInt(try d.mem_ap_reg(mem_ap, 0xF4));
}

pub fn mem_ap_reg(d: *DebugProbe, mem_ap: MEM_AP, addr: u8) !u32 {
    _ = try d.read_ap_register(@backingInt(mem_ap), @truncate(addr >> 4), @truncate(addr));
    return d.read_dp_register(.rdbuff);
}

pub fn mem_ap_tar_set(d: *DebugProbe, mem_ap: MEM_AP, value: u32) !void {
    try d.write_ap_register(@backingInt(mem_ap), 0x0, 0x4, value);
}

pub fn mem_ap_root_component(d: *DebugProbe, mem_ap: MEM_AP) !CoresightComponent {
    const base = try d.mem_ap_base(mem_ap);
    const base_addr: u32 = @as(u32, base.base_addr) << 12;

    return .{
        .mem_ap = mem_ap,
        .base_addr = base_addr,
    };
}

/// This is a handle for a ROM Table
pub const ROM_Table = struct {
    mem_ap: MEM_AP,
    base_addr: u32,

    pub fn iterator(r: ROM_Table, probe: *DebugProbe) Iterator {
        return .{
            .probe = probe,
            .mem_ap = r.mem_ap,
            .base_addr = r.base_addr,
        };
    }

    pub const Iterator = struct {
        probe: *DebugProbe,
        mem_ap: MEM_AP,
        base_addr: u32,
        pos: u12 = 0,

        pub const max_entries = 960;

        pub fn next(it: *Iterator) !?ROM_Entry {
            if (it.pos >= max_entries)
                return null;

            const entry_addr: u32 = it.base_addr + (4 * it.pos);
            try it.probe.mem_ap_tar_set(it.mem_ap, entry_addr);
            const entry: ROM_Entry = @fromBackingInt(try it.probe.mem_ap_drw(it.mem_ap));
            defer it.pos += 1;

            return switch (entry) {
                .terminator => blk: {
                    it.pos = max_entries;
                    break :blk null;
                },
                else => entry,
            };
        }
    };
};

/// In many cases you can assume that there's only one MEM_AP, this functions
/// figures out which AP address it is, and errors if there happens to be more
/// than one. Also returns an error if there is no MEM_AP somehow.
pub fn get_lone_mem_ap(d: *DebugProbe) !ap.mem.MEM_AP {
    var it = d.ap_iterator();
    const mem_ap: MEM_AP = while (try it.next()) |entry| {
        if (entry.idr.class == .memory) {
            if (entry.idr.arm_ap()) |arm_ap| {
                log.debug("Found ARM AP: {}", .{arm_ap});
                break @bitCast(entry.num);
            }
        }
    } else return error.NotFound;

    return while (try it.next()) |entry| {
        if (entry.idr.class == .memory)
            return error.MoreThanOne;
    } else mem_ap;
}

pub const CoresightComponent = struct {
    mem_ap: MEM_AP,
    base_addr: u32,
};

fn coresight_quad(d: *DebugProbe, comptime T: type, offset: u32, comp: CoresightComponent) !T {
    var quad: T = undefined;
    inline for (0..4) |i| {
        try d.mem_ap_tar_set(comp.mem_ap, comp.base_addr + offset + (4 * i));
        const raw_value = try d.mem_ap_drw(comp.mem_ap);
        quad[i] = if (@typeInfo(@TypeOf(quad[i])) == .int)
            raw_value
        else
            @fromBackingInt(raw_value);
    }

    return quad;
}

/// This function validates the preambles, and returns an error if they
/// don't match expected values
pub fn coresight_class(d: *DebugProbe, comp: CoresightComponent) !coresight.Class {
    const cidr_offset = coresight.cidr_offset;
    const cidr = blk: {
        var cidr: coresight.ComponentIdentificationRegisters = undefined;
        inline for (0..4) |i| {
            try d.mem_ap_tar_set(comp.mem_ap, comp.base_addr + cidr_offset + (4 * i));
            cidr[i] = @fromBackingInt(try d.mem_ap_drw(comp.mem_ap));
            const expected_preamble = expected: {
                const ti = @typeInfo(@TypeOf(cidr[i])).@"struct";
                break :expected inline for (ti.field_names, ti.field_types, ti.field_attrs) |name, field_type, attr| {
                    if (std.mem.eql(u8, name, "preamble")) {
                        break @as(*const field_type, @ptrCast(@alignCast(attr.default_value_ptr.?))).*;
                    }
                } else unreachable;
            };

            if (expected_preamble != cidr[i].preamble)
                return error.InvalidPreamble;
        }

        break :blk cidr;
    };

    return cidr[1].class;
}

pub const CoresightVariant = union(coresight.Class) {
    generic_verification,
    rom_table: ROM_Table,
    coresight,
    peripheral_test_block,
    generic_ip,
    no_standardized_layout,
};

pub fn coresight_variant(d: *DebugProbe, component: CoresightComponent) !CoresightVariant {
    const class = try d.coresight_class(component);
    return switch (class) {
        .rom_table => .{
            .rom_table = .{
                .mem_ap = component.mem_ap,
                .base_addr = component.base_addr,
            },
        },
        .generic_verification => .generic_verification,
        .coresight => .coresight,
        .peripheral_test_block => .peripheral_test_block,
        .generic_ip => .generic_ip,
        .no_standardized_layout => .no_standardized_layout,
        _ => error.Unrecognized,
    };
}

pub fn recursive_rom_table_scan(d: *DebugProbe, component: CoresightComponent) !void {
    const pidr_low = try d.coresight_quad(coresight.PeripheralIdentificationRegistersLow, coresight.pidr_low_offset, component);
    const pidr_high = try d.coresight_quad(coresight.PeripheralIdentificationRegistersHigh, coresight.pidr_high_offset, component);
    const jep106_id: coresight.JEP106_ID = .{
        .des_0 = pidr_low[1].des_0,
        .des_1 = pidr_low[2].des_1,
    };
    const des_2 = pidr_high[0].des_2;
    const part_number: coresight.PartNumber = .{
        .part_0 = pidr_low[0].part_0,
        .part_1 = pidr_low[1].part_1,
    };

    const jedec: coresight.JEDEC_Code = .{
        .jep106 = jep106_id,
        .continuation = des_2,
    };

    std.log.info("component base addr: 0x{X}", .{component.base_addr});
    std.log.info("  JEDEC Code: {f}", .{jedec});
    std.log.info("  Part Number: {} 0x{X}", .{ @backingInt(part_number), @backingInt(part_number) });
    std.log.info("  size: 0x{X}", .{pidr_high[0].size});
    std.log.info("  jedec: 0x{X}", .{pidr_low[2].jedec});
    std.log.info("  revision: 0x{X}", .{pidr_low[2].revision});
    std.log.info("  cmod: 0x{X}", .{pidr_low[3].cmod});
    std.log.info("  revand: 0x{X}", .{pidr_low[3].revand});
    const rom_table = switch (try d.coresight_variant(component)) {
        .rom_table => |rt| rt,
        else => |class| {
            log.info("unhandled: {}", .{class});
            return;
        },
    };

    var it = rom_table.iterator(d);
    while (try it.next()) |entry| {
        const component_addr = entry.addr(it.base_addr);

        try d.recursive_rom_table_scan(.{
            .mem_ap = component.mem_ap,
            .base_addr = component_addr,
        });
    }
}

pub fn scan(d: *DebugProbe) !void {
    var it = d.ap_iterator();
    while (try it.next()) |entry| {
        log.info("Found AP: {} IDR={}", .{ entry.num, entry.idr });
    }

    const ctrl_stat = try d.read_dp_register(.ctrl_stat);
    log.info("ctrl stat: {}", .{ctrl_stat});
}

fn idle(d: *const DebugProbe, cycles: u5) void {
    d.write_bits(cycles, 0);
}

fn read_ap_register(d: *DebugProbe, ap_sel: u8, ap_banksel: u4, addr: u4) !u32 {
    //log.debug("read_ap_register: ap_sel=0x{X} ap_banksel=0x{X} addr=0x{X}", .{ ap_sel, ap_banksel, addr });
    try d.select(ap_sel, 0, ap_banksel);
    return d.read_txn(.ap, addr);
}

fn write_ap_register(d: *DebugProbe, ap_sel: u8, ap_banksel: u4, addr: u4, value: u32) !void {
    try d.select(ap_sel, 0, ap_banksel);
    return d.write_txn(.ap, addr, value);
}

fn select(d: *DebugProbe, ap_sel: u8, dp_banksel: u4, ap_banksel: u4) !void {
    //log.debug("select: ap_sel=0x{X} dp_banksel=0x{X} ap_banksel=0x{X}", .{ ap_sel, dp_banksel, ap_banksel });
    d.write_dp_register(.select, .{
        .ap_sel = ap_sel,
        .dp_banksel = dp_banksel,
        .ap_banksel = ap_banksel,
    }) catch |err| switch (err) {
        error.Fault => {
            const ctrl_stat = try d.read_dp_register(.ctrl_stat);
            log.err("  CTRL/STAT: {}", .{ctrl_stat});
            return err;
        },
        else => |e| return e,
    };

    d.scratch.select = .{
        .dp_banksel = dp_banksel,
        .ap = .{
            .sel = ap_sel,
            .banksel = ap_banksel,
        },
    };
}

pub fn deinit(d: *const DebugProbe) void {
    d.read_mode();
    d.pio.sm_set_enabled(d.sm, false);
}

pub fn line_reset(d: *const DebugProbe) void {
    d.write_bits(32, 0xFFFFFFFF);
    d.write_bits(19, 0xFFFFFFFF);

    d.write_bits(3, 0x0);
}

pub const Target = enum(u32) {
    rp2040_core0 = 0x01002927,
    rp2040_core1 = 0x11002927,
    rp2040_rescue = 0xf1002927,
};

pub const SWD_Request = packed struct(u8) {
    start: u1 = 1,
    ap_n_dp: u1,
    rnw: u1,
    a: u2,
    parity: u1,
    stop: u1,
    park: u1,
};

fn write(d: *const DebugProbe, comptime T: type, value: T) void {
    const bits = @bitSizeOf(T);
    comptime assert(bits <= 32, .{});
    d.write_bits(bits, @as(@Int(.unsigned, bits), @bitCast(value)));
}

fn write_activation_code(d: *const DebugProbe, ac: dp.ActivationCode) void {
    d.write_bits(ac.bits(), ac.value());
}

fn dormant_to_swd(d: *const DebugProbe, ac: dp.ActivationCode) void {
    d.write_bits(8, 0xFF);

    // Alert sequence. 128-bit number
    d.write_bits(32, 0x6209F392);
    d.write_bits(32, 0x86852D95);
    d.write_bits(32, 0xE3DDAFE9);
    d.write_bits(32, 0x19BC0EA2);

    d.write_bits(4, 0x0);

    // activation code
    d.write_activation_code(ac);
}

pub const TargetSelectOptions = struct {
    target: Target,
    activation_code: dp.ActivationCode,
};

pub fn target_select(d: *DebugProbe, opts: TargetSelectOptions) !dp.IdentificationRegister {
    d.dormant_to_swd(opts.activation_code);
    d.line_reset();

    const ent = comptime dp.Register.targetsel.entry(.v2).?;
    const req: swd.PacketRequest = .from(.write, .dp, ent.addr);
    const value: u32 = @backingInt(opts.target);
    const parity: u1 = @intFromBool(@popCount(value) % 2 != 0);
    d.write(@TypeOf(req), req);
    d.hiz_clocks(5);
    d.write(u32, @backingInt(opts.target));
    d.write(u1, parity);

    const ret = try d.read_dp_register(.dpidr);
    try d.clear_sticky_flags();
    return ret;
}

pub fn powerup(d: *DebugProbe) !void {
    var cs = try d.read_dp_register(.ctrl_stat);
    cs.sys_powerup_req = true;
    cs.dbg_powerup_req = true;
    try d.write_dp_register(.ctrl_stat, cs);
    var retries: u32 = 100;
    while (retries > 0) : (retries -= 1) {
        cs = try d.read_dp_register(.ctrl_stat);
        if (cs.sys_powerup_ack and cs.dbg_powerup_ack)
            break;
    } else {
        log.err("powerup failed retries", .{});
    }
}

pub fn sys_powerup(d: *DebugProbe) !void {
    var cs = try d.read_dp_register(.ctrl_stat);
    cs.sys_powerup_req = true;
    cs.dbg_powerup_req = false;
    try d.write_dp_register(.ctrl_stat, cs);
    var retries: u32 = 100;
    while (retries > 0) : (retries -= 1) {
        cs = try d.read_dp_register(.ctrl_stat);
        if (cs.sys_powerup_ack)
            break;
    } else {
        log.err("sys powerup failed retries", .{});
    }
}

pub fn dbg_powerup(d: *DebugProbe) !void {
    var cs = try d.read_dp_register(.ctrl_stat);
    cs.sys_powerup_req = false;
    cs.dbg_powerup_req = true;
    try d.write_dp_register(.ctrl_stat, cs);
    var retries: u32 = 100;
    while (retries > 0) : (retries -= 1) {
        cs = try d.read_dp_register(.ctrl_stat);
        if (cs.dbg_powerup_ack)
            break;
    } else {
        log.err("dbg powerup failed retries", .{});
    }
}

fn expect_ack(d: *const DebugProbe, expected: swd.Ack) !void {
    const actual = d.read(swd.Ack);
    if (expected != actual) {
        log.err("expected {} for ACK, got {}", .{ expected, actual });
        return error.Ack;
    }
}

pub fn write_dp_register(d: *DebugProbe, comptime r: dp.Register, reg: r.Type()) Error!void {
    const ent = comptime r.entry(.v2).?;
    if (r.needs_select(.v2)) {
        const bank_select: u4 = @truncate(@backingInt(ent.bank_select));
        if (d.scratch.select.dp_banksel != bank_select) {
            log.debug("{} needs select", .{r});
            try d.select(0, bank_select, 0);
        }
    }

    try d.write_txn(.dp, ent.addr, @bitCast(reg));
}

fn write_txn(d: *const DebugProbe, port: swd.PacketRequest.Port, addr: u4, value: u32) !void {
    const req: swd.PacketRequest = .from(.write, port, addr);
    const parity: u1 = @intFromBool(@popCount(value) % 2 != 0);
    d.write(@TypeOf(req), req);
    d.hiz_clocks(1);
    switch (d.read(swd.Ack)) {
        .success => {},
        .fault => {
            //log.err("FAULT received", .{});
            return error.Fault;
        },
        .wait => return error.Wait,
        else => |ack| {
            log.err("WRITE: invalid ack: {} req: 0x{X} {} popcount={}", .{ ack, @backingInt(req), req, @popCount(@backingInt(req)) });
            return error.Protocol;
        },
    }

    d.hiz_clocks(1);
    d.write(u32, value);
    d.write(u1, parity);
}

pub const Error = error{
    Fault,
    Wait,
    Parity,
    Protocol,
};

fn read_txn(d: *const DebugProbe, port: swd.PacketRequest.Port, addr: u4) Error!u32 {
    const req: swd.PacketRequest = .from(.read, port, addr);
    d.write(@TypeOf(req), req);
    d.hiz_clocks(1);
    switch (d.read(swd.Ack)) {
        .success => {},
        .fault => {
            //log.err("FAULT received", .{});
            log.err("READ: Fault: req: 0x{X} {} popcount={}", .{ @backingInt(req), req, @popCount(@backingInt(req)) });
            return error.Fault;
        },
        .wait => return error.Wait,
        else => |ack| {
            log.err("READ: invalid ack: {} req: 0x{X} {} popcount={}", .{ ack, @backingInt(req), req, @popCount(@backingInt(req)) });
            return error.Protocol;
        },
    }
    const data = d.read(u32);
    const parity = d.read(u1);
    d.hiz_clocks(1);

    const set_bits = @popCount(data) + @popCount(parity);
    if (set_bits % 2 != 0)
        return error.Parity;

    return data;
}

pub fn clear_sticky_flags(d: *DebugProbe) !void {
    try d.write_dp_register(.abort, .{
        .sticky_err_clear = true,
        .sticky_cmp_clear = true,
        .sticky_overrun_clear = true,
    });
}

/// The register is comptime here because there's no use in having it runtime,
/// and that let's us constrict the type we get back.
pub fn read_dp_register(d: *DebugProbe, comptime r: dp.Register) Error!r.Type() {
    const ent = comptime r.entry(.v2).?;
    if (r.needs_select(.v2)) {
        const bank_select: u4 = @truncate(@backingInt(ent.bank_select));
        if (d.scratch.select.dp_banksel != bank_select) {
            log.debug("{} needs select", .{r});
            try d.select(0, bank_select, 0);
        }
    }

    const res = try d.read_txn(.dp, ent.addr);
    return @bitCast(res);
}

pub fn read(d: *const DebugProbe, comptime T: type) T {
    const bits = @bitSizeOf(T);
    comptime assert(bits <= 32, .{});
    return @bitCast(@as(@Int(.unsigned, bits), @truncate(d.read_bits(bits))));
}

pub fn set_swclk_freq_khz(
    d: *const DebugProbe,
    clock_config: *const rp2xxx.clocks.config.Global,
    freq_khz: u32,
) void {
    const sysclk_khz = clock_config.get_frequency(.clk_sys).? / 1000;
    const divider = std.math.clamp((((sysclk_khz + freq_khz - 1) / freq_khz) + 3) / 4, 1, 65535);
    d.pio.sm_set_clkdiv(d.sm, .{
        .int = @intCast(divider),
        .frac = 0,
    });
}

pub fn write_mode(d: *const DebugProbe) void {
    d.write_cmd_blocking(.skip, .out, 0);
    d.wait_idle();
}

pub fn read_mode(d: *const DebugProbe) void {
    d.write_cmd_blocking(.skip, .in, 0);
    d.wait_idle();
}

fn wait_idle(d: *const DebugProbe) void {
    const regs = d.pio.get_regs();
    const mask = @as(u4, 1) << @backingInt(d.sm);
    regs.FDEBUG.write(.{ .TXSTALL = mask });
    while (true) {
        const fdebug = regs.FDEBUG.read();
        if (fdebug.TXSTALL & mask != 0)
            break;
    }
}

pub fn read_bits(d: *const DebugProbe, bit_count: u8) u32 {
    d.write_cmd_blocking(.read, .in, bit_count);
    const data = d.pio.sm_blocking_read(d.sm);
    return data >> @intCast(32 - bit_count);
}

pub fn hiz_clocks(d: *const DebugProbe, bit_count: u8) void {
    d.write_cmd_blocking(.turnaround, .in, bit_count);
    d.write_blocking(0);
}

pub fn write_bits(d: *const DebugProbe, bit_count: u8, data: u32) void {
    d.write_cmd_blocking(.write, .out, bit_count);
    d.write_blocking(data);
}

fn write_blocking(d: *const DebugProbe, value: u32) void {
    d.pio.sm_blocking_write(d.sm, value);
}

fn write_cmd_blocking(d: *const DebugProbe, cmd: Command, dir: Command.Direction, bit_count: u8) void {
    assert(bit_count <= 32, .{});
    d.write_blocking(@backingInt(Command.Word.init(d, cmd, dir, bit_count)));
}

const program = blk: {
    @setEvalBranchQuota(20000);
    break :blk rp2xxx.pio.assemble(@embedFile("swd.pio"), .{}).get_program_by_name("probe");
};

const write_cmd: u5 = program.get_label_index("write_cmd").?;
const read_cmd: u5 = program.get_label_index("read_cmd").?;
const turnaround_cmd: u5 = program.get_label_index("turnaround_cmd").?;
const get_next_cmd: u5 = program.get_label_index("get_next_cmd").?;

const adi = @import("adi.zig");
const dp = adi.dp;
const swd = dp.swd;
const ap = adi.ap;
const AP = ap.AP;
const MEM_AP = ap.mem.MEM_AP;

const coresight = @import("coresight.zig");
const ROM_Entry = coresight.ROM_Entry;

const microzig = @import("microzig");
const rp2xxx = microzig.hal;
const gpio = rp2xxx.gpio;
const Instruction = rp2xxx.pio.Instruction;
const assert = microzig.assert;

const std = @import("std");
const log = std.log.scoped(.probe);

const DebugProbe = @This();
