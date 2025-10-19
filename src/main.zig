const std = @import("std");
const Allocator = std.mem.Allocator;

// Result type (Either/Result monad)
fn Result(comptime T: type, comptime E: type) type {
    return union(enum) {
        ok: T,
        err: E,

        const Self = @This();

        pub fn map(self: Self, comptime U: type, comptime f: fn (T) U) Result(U, E) {
            return switch (self) {
                .ok => |val| .{ .ok = f(val) },
                .err => |e| .{ .err = e },
            };
        }

        pub fn flatMap(self: Self, comptime U: type, comptime f: fn (T) Result(U, E)) Result(U, E) {
            return switch (self) {
                .ok => |val| f(val),
                .err => |e| .{ .err = e },
            };
        }

        pub fn mapErr(self: Self, comptime F: type, comptime f: fn (E) F) Result(T, F) {
            return switch (self) {
                .ok => |val| .{ .ok = val },
                .err => |e| .{ .err = f(e) },
            };
        }

        pub fn unwrapOr(self: Self, default: T) T {
            return switch (self) {
                .ok => |val| val,
                .err => default,
            };
        }
    };
}

// Option type (Maybe monad)
fn Option(comptime T: type) type {
    return union(enum) {
        some: T,
        none,

        const Self = @This();

        pub fn map(self: Self, comptime U: type, comptime f: fn (T) U) Option(U) {
            return switch (self) {
                .some => |val| .{ .some = f(val) },
                .none => .none,
            };
        }

        pub fn flatMap(self: Self, comptime U: type, comptime f: fn (T) Option(U)) Option(U) {
            return switch (self) {
                .some => |val| f(val),
                .none => .none,
            };
        }

        pub fn filter(self: Self, comptime predicate: fn (T) bool) Self {
            return switch (self) {
                .some => |val| if (predicate(val)) self else .none,
                .none => .none,
            };
        }

        pub fn unwrapOr(self: Self, default: T) T {
            return switch (self) {
                .some => |val| val,
                .none => default,
            };
        }
    };
}

// List type with functional operations
fn List(comptime T: type) type {
    return struct {
        items: []const T,
        allocator: Allocator,

        const Self = @This();

        pub fn init(allocator: Allocator, items: []const T) !Self {
            const copy = try allocator.alloc(T, items.len);
            @memcpy(copy, items);
            return Self{ .items = copy, .allocator = allocator };
        }

        pub fn deinit(self: Self) void {
            self.allocator.free(self.items);
        }

        pub fn map(self: Self, comptime U: type, comptime f: fn (T) U) !List(U) {
            const result = try self.allocator.alloc(U, self.items.len);
            for (self.items, 0..) |item, i| {
                result[i] = f(item);
            }
            return List(U){ .items = result, .allocator = self.allocator };
        }

        pub fn filter(self: Self, comptime predicate: fn (T) bool) !Self {
            var count: usize = 0;
            for (self.items) |item| {
                if (predicate(item)) count += 1;
            }

            const result = try self.allocator.alloc(T, count);
            var idx: usize = 0;
            for (self.items) |item| {
                if (predicate(item)) {
                    result[idx] = item;
                    idx += 1;
                }
            }
            return Self{ .items = result, .allocator = self.allocator };
        }

        pub fn foldl(self: Self, comptime U: type, initial: U, comptime f: fn (U, T) U) U {
            var acc = initial;
            for (self.items) |item| {
                acc = f(acc, item);
            }
            return acc;
        }

        pub fn foldr(self: Self, comptime U: type, initial: U, comptime f: fn (T, U) U) U {
            var acc = initial;
            var i = self.items.len;
            while (i > 0) {
                i -= 1;
                acc = f(self.items[i], acc);
            }
            return acc;
        }

        pub fn take(self: Self, n: usize) !Self {
            const len = @min(n, self.items.len);
            const result = try self.allocator.alloc(T, len);
            @memcpy(result, self.items[0..len]);
            return Self{ .items = result, .allocator = self.allocator };
        }

        pub fn drop(self: Self, n: usize) !Self {
            if (n >= self.items.len) {
                const empty = try self.allocator.alloc(T, 0);
                return Self{ .items = empty, .allocator = self.allocator };
            }
            const len = self.items.len - n;
            const result = try self.allocator.alloc(T, len);
            @memcpy(result, self.items[n..]);
            return Self{ .items = result, .allocator = self.allocator };
        }
    };
}

// Pure helper functions
fn square(x: i32) i32 {
    return x * x;
}

fn isEven(x: i32) bool {
    return @mod(x, 2) == 0;
}

fn add(a: i32, b: i32) i32 {
    return a + b;
}

fn safeDiv(a: i32, b: i32) Result(i32, []const u8) {
    if (b == 0) {
        return .{ .err = "division by zero" };
    }
    return .{ .ok = @divTrunc(a, b) };
}

fn parseNumber(s: []const u8) Option(i32) {
    const val = std.fmt.parseInt(i32, s, 10) catch return .none;
    return .{ .some = val };
}

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    var stdout_buffer: [1024]u8 = undefined;
    var stdout_writer = std.fs.File.stdout().writer(&stdout_buffer);
    const stdout = &stdout_writer.interface;
    defer stdout.flush() catch {};

    // Example 1: Result monad
    try stdout.print("=== Result Monad ===\n", .{});
    const div1 = safeDiv(10, 2);
    const div2 = safeDiv(10, 0);

    try stdout.print("10 / 2 = {}\n", .{div1.unwrapOr(-1)});
    try stdout.print("10 / 0 = {}\n", .{div2.unwrapOr(-1)});

    // Chaining operations
    const result = safeDiv(20, 4).map(i32, square);
    try stdout.print("(20 / 4)² = {}\n\n", .{result.unwrapOr(-1)});

    // Example 2: Option monad
    try stdout.print("=== Option Monad ===\n", .{});
    const num1 = parseNumber("42");
    const num2 = parseNumber("not a number");

    try stdout.print("Parse '42': {}\n", .{num1.unwrapOr(-1)});
    try stdout.print("Parse 'not a number': {}\n", .{num2.unwrapOr(-1)});

    const doubled = num1.map(i32, square);
    try stdout.print("42² = {}\n\n", .{doubled.unwrapOr(-1)});

    // Example 3: List operations (functional style)
    try stdout.print("=== List Operations ===\n", .{});
    const numbers = [_]i32{ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 };
    const list = try List(i32).init(allocator, &numbers);
    defer list.deinit();

    // Map
    const squared = try list.map(i32, square);
    defer squared.deinit();
    try stdout.print("Squared: ", .{});
    for (squared.items) |x| try stdout.print("{} ", .{x});
    try stdout.print("\n", .{});

    // Filter
    const evens = try list.filter(isEven);
    defer evens.deinit();
    try stdout.print("Evens: ", .{});
    for (evens.items) |x| try stdout.print("{} ", .{x});
    try stdout.print("\n", .{});

    // Fold (sum)
    const sum = list.foldl(i32, 0, add);
    try stdout.print("Sum: {}\n", .{sum});

    // Chaining operations
    const result_list = try evens.map(i32, square);
    defer result_list.deinit();
    try stdout.print("Even numbers squared: ", .{});
    for (result_list.items) |x| try stdout.print("{} ", .{x});
    try stdout.print("\n", .{});

    // Take and drop
    const first_five = try list.take(5);
    defer first_five.deinit();
    try stdout.print("First 5: ", .{});
    for (first_five.items) |x| try stdout.print("{} ", .{x});
    try stdout.print("\n", .{});

    const without_first_five = try list.drop(5);
    defer without_first_five.deinit();
    try stdout.print("Drop 5: ", .{});
    for (without_first_five.items) |x| try stdout.print("{} ", .{x});
    try stdout.print("\n", .{});
}
