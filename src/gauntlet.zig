//! This module acts as RPC glue between the DAQ system and the DUT.
//!
//! The DUT defines it's own tests and executes them. Assertions on physical
//! phenomina are done by the DAQ, which may abort the test on failure.
//!
//! The messaging protocol is fairly straight forward, and is initially intended
//! to work over RTT, but will be able to work over any reliable stream.
//!
//! The DAQ has full control of the DUT, so it can halt it and inspect it at any
//! time, it doesn't need to ask for anything. The DUT must communicate via RPC
//! to request signals for tests, and

pub const RequestTag = enum(u16) {
    gpio,
};

pub const ExpectTag = enum(u16) {
    gpio,
};

/// Request
pub const Request = union(RequestTag) {
    gpio,
    suite_begin: []const u8,
    suite_end,
    case_begin: []const u8,
    case_end,
    setup_begin,
    setup_end,
    teardown_begin,
    teardown_end,
};

/// Make assertions about the physical phenomina that the DAQ should be able to observe.
pub const Expect = union(ExpectTag) {
    gpio,
};

pub const Client = struct {
    reader: rtt.Reader,
    writer: rtt.Writer,

    const microzig = @import("microzig");
    const rtt = microzig.cpu.rtt.RTT(.{
        .up_channels = &.{
            .{ .name = "RPC", .buffer_size = 256, .mode = .block_if_full },
            .{ .name = "Logger", .buffer_size = 1024, .mode = .block_if_full },
        },
        .down_channels = &.{
            .{ .name = "RPC", .buffer_size = 256, .mode = .block_if_full },
        },
        .linker_section = ".bss",
    });

    pub fn init() Client {
        rtt.init();
        return .{
            .writer = rtt.writer(0, &.{}),
            .reader = rtt.reader(0, &.{}),
        };
    }

    pub fn begin_suite(c: *Client, name: []const u8) !void {
        const w = &c.writer.interface;
        _ = w;
        _ = name;
    }

    pub fn end_suite(c: *Client) !void {
        _ = c;
    }

    pub fn begin_case(c: *Client, name: []const u8) !void {
        _ = c;
        _ = name;
    }

    pub fn end_case(c: *Client) !void {
        _ = c;
    }

    pub fn begin_setup(c: *Client) !void {
        _ = c;
    }

    pub fn end_setup(c: *Client) !void {
        _ = c;
    }

    pub fn begin_teardown(c: *Client) !void {
        _ = c;
    }

    pub fn end_teardown(c: *Client) !void {
        _ = c;
    }

    pub fn log(
        comptime level: std.log.Level,
        comptime scope: @TypeOf(.enum_literal),
        comptime format: []const u8,
        args: anytype,
    ) void {
        const log_send = rtt.up_channel(1);
        var writer = log_send.writer(&.{});
        writer.interface.print("{} [{s}] ({t}): " ++ format ++ "\r\n", .{
            @as(u64, @backingInt(microzig.hal.time.get_time_since_boot())),
            level.asText(),
            scope,
        } ++ args);
        writer.interface.flush() catch {};
    }
};

pub const TestCtx = struct {
    client: Client,

    pub fn init() TestCtx {
        return .{
            .client = .init(),
        };
    }

    pub fn run_tests(t: *TestCtx, suites: []const TestSuite) void {
        for (suites) |suite|
            t.run_suite(&suite) catch |err| t.fatal_err(err);
    }

    pub fn run_suite(t: *TestCtx, suite: *const TestSuite) !void {
        try t.client.begin_suite(suite.name);

        // Deepest tests run first, as they likely have smaller scope, and are
        // more likely to be depended upon.
        for (suite.suites) |s|
            try t.run_suite(&s);

        for (suite.tests) |test_case| {
            if (suite.setup) |setup| {
                try t.client.begin_setup();
                try setup(t);
                try t.client.end_setup();
            }

            try t.client.begin_case(test_case.name);
            try test_case.func(t);
            try t.client.end_case();

            if (suite.teardown) |teardown| {
                try t.client.begin_teardown();
                try teardown(t);
                try t.client.end_teardown();
            }
        }

        try t.client.end_suite();
    }

    pub fn fatal_err(t: *TestCtx, err: anyerror) noreturn {
        _ = t;
        err catch {};
        @panic("Should have died by now");
    }

    pub fn assert_eql(t: *TestCtx, expected: anytype, actual: anytype) !void {
        _ = t;
        const T = @TypeOf(actual);
        if (actual != @as(T, expected))
            return error.AssertionFailed;
    }
};

pub const TestSuite = struct {
    name: []const u8,
    /// Nested suites are run before the tests in the current suite
    suites: []const TestSuite = &.{},
    tests: []const TestCase,
    /// Run before each test in the suite
    setup: ?*const SetupFn = null,
    /// Run after each test in the suite
    teardown: ?*const TeardownFn = null,
};

pub const TestFn = fn (t: *TestCtx) anyerror!void;
pub const SetupFn = TestFn;
pub const TeardownFn = TestFn;

pub const TestCase = struct {
    name: []const u8,
    func: *const TestFn,

    pub fn basic(name: []const u8, func: *const TestFn) TestCase {
        return .{
            .name = name,
            .func = func,
        };
    }
};

pub const std = @import("std");
