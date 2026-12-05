const test = require("node:test");
const assert = require("node:assert/strict");
const { canAssignRole, requireLegacyTimeline } = require("../lib/admin");

test("role assignments follow the Firestore permission matrix", () => {
  assert.equal(canAssignRole("user_manager", "project_manager", "customer"), false);
  assert.equal(canAssignRole("user_manager", "customer", "customer"), true);
  assert.equal(canAssignRole("user_manager", "customer", "admin"), false);
  assert.equal(canAssignRole("admin", "project_manager", "customer"), true);
  assert.equal(canAssignRole("admin", "admin", "customer"), false);
  assert.equal(canAssignRole("admin", "customer", "super_admin"), false);
  assert.equal(canAssignRole("super_admin", "admin", "customer"), true);
});

test("legacy phase functions reject the new timeline format", () => {
  assert.doesNotThrow(() => requireLegacyTimeline({ phases: [] }));
  assert.throws(
    () => requireLegacyTimeline({ progressBasisPoints: 0 }),
    (error) => error.code === "failed-precondition",
  );
});
