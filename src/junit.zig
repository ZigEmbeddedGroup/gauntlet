pub const TestSuites = struct {
    name: []const u8,
    tests: usize,
    failures: usize,
    errors: usize,
    skipped: usize,
    assertions: usize,
    time: usize,
    timestamp: []const u8,
};

pub const TestSuite = struct {
    name: []const u8,
    tests: usize,
    failures: usize,
    errors: usize,
    skipped: usize,
    assertions: usize,
    time: usize,
    timestamp: []const u8,
    file: []const u8,

    /// system-out
    stdout: []const u8,
    /// system-err
    stderr: []const u8,

    pub const Properties = std.StringMap([]const u8);
};

pub const TestCase = struct {
    name: []const u8,
    classname: []const u8,
    assertions: usize,
    time: usize,
    file: []const u8,
    line: u32,
    /// system-out
    stdout: []const u8,
    /// system-err
    stderr: []const u8,

    pub const Properties = std.StringMap([]const u8);

    // Can have child elements:
    // - skipped
    // - failure
    // - error
    //
    // They can also contain text, which is a stack track
};

const std = @import("std");
