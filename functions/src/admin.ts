import { timingSafeEqual } from "node:crypto";
import { HttpsError } from "firebase-functions/v2/https";

export type AdminPermission =
  | "services.manage"
  | "users.manage"
  | "projects.manage"
  | "audit.view";

export type AdminRole =
  | "super_admin"
  | "admin"
  | "service_manager"
  | "user_manager"
  | "project_manager";

export const ROLE_PERMISSIONS: Record<AdminRole, AdminPermission[]> = {
  super_admin: [
    "services.manage",
    "users.manage",
    "projects.manage",
    "audit.view",
  ],
  admin: [
    "services.manage",
    "users.manage",
    "projects.manage",
    "audit.view",
  ],
  service_manager: ["services.manage"],
  user_manager: ["users.manage"],
  project_manager: ["projects.manage"],
};

export function canAssignRole(
  actorRole: AdminRole,
  role: AdminRole | "customer",
  targetRole: unknown,
): boolean {
  if (actorRole === "super_admin") return true;
  if (["super_admin", "admin", "user_manager"].includes(String(targetRole))) {
    return false;
  }
  if (actorRole === "admin") {
    return ["customer", "service_manager", "project_manager"].includes(role);
  }
  return actorRole === "user_manager" && role === "customer";
}

export function requireLegacyTimeline(project: Record<string, unknown>): void {
  if ("progressBasisPoints" in project) {
    throw new HttpsError(
      "failed-precondition",
      "Actualiza este proyecto desde el panel compatible con la nueva línea de tiempo.",
    );
  }
}

export function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

export function requireString(
  value: unknown,
  field: string,
  maxLength = 500,
): string {
  if (typeof value !== "string") {
    throw new HttpsError("invalid-argument", `El campo ${field} no es válido.`);
  }
  const trimmed = value.trim();
  if (!trimmed || trimmed.length > maxLength) {
    throw new HttpsError(
      "invalid-argument",
      `El campo ${field} debe tener entre 1 y ${maxLength} caracteres.`,
    );
  }
  return trimmed;
}

export function requireNonNegativeInteger(
  value: unknown,
  field: string,
): number {
  if (
    typeof value !== "number" ||
    !Number.isInteger(value) ||
    value < 0 ||
    value > 1_000_000_000
  ) {
    throw new HttpsError("invalid-argument", `El campo ${field} no es válido.`);
  }
  return value;
}

export function requireOptionalString(
  value: unknown,
  field: string,
  maxLength: number,
): string | undefined {
  if (value === undefined || value === null) return undefined;
  if (typeof value !== "string") {
    throw new HttpsError("invalid-argument", `El campo ${field} no es válido.`);
  }
  const trimmed = value.trim();
  if (trimmed.length > maxLength) {
    throw new HttpsError(
      "invalid-argument",
      `El campo ${field} excede ${maxLength} caracteres.`,
    );
  }
  return trimmed;
}

export function secureSecretMatches(value: unknown, expected: string): boolean {
  if (typeof value !== "string") return false;
  const provided = Buffer.from(value);
  const secret = Buffer.from(expected);
  return (
    provided.length === secret.length &&
    timingSafeEqual(provided, secret)
  );
}
