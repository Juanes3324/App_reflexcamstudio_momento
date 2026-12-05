const assert = require("node:assert/strict");
const { test } = require("node:test");
const { parseBookingLocation } = require("../lib/booking_location");

test("external location accepts an address without coordinates", () => {
  assert.deepEqual(
    parseBookingLocation({ type: "external" }, " Calle 123 "),
    { type: "external", address: "Calle 123" },
  );
});

test("external location accepts valid coordinates without an address", () => {
  assert.deepEqual(
    parseBookingLocation({ type: "external", latitude: 4.7, longitude: -74 }, ""),
    { type: "external", address: "", latitude: 4.7, longitude: -74 },
  );
});

test("external location rejects missing or invalid coordinates", () => {
  for (const location of [
    { type: "external" },
    { type: "external", latitude: 4.7 },
    { type: "external", latitude: Infinity, longitude: 0 },
    { type: "external", latitude: 91, longitude: 0 },
    { type: "external", latitude: 0, longitude: -181 },
  ]) {
    assert.throws(() => parseBookingLocation(location, ""), {
      code: "invalid-argument",
    });
  }
  assert.throws(
    () => parseBookingLocation({ type: "external", latitude: 4.7 }, "Calle 123"),
    { code: "invalid-argument" },
  );
});
