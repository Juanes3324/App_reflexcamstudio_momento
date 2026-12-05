import { HttpsError } from "firebase-functions/v2/https";

export interface BookingLocation {
  type: "studio" | "external";
  address: string;
  latitude?: number;
  longitude?: number;
}

export function parseBookingLocation(
  location: Record<string, unknown>,
  address: string,
): BookingLocation {
  const locationType = location.type;
  if (locationType !== "studio" && locationType !== "external") {
    throw new HttpsError("invalid-argument", "La ubicación no es válida.");
  }

  const parsedLocation: BookingLocation = {
    type: locationType,
    address: address.trim(),
  };
  if (locationType === "external") {
    const latitude = location.latitude;
    const longitude = location.longitude;
    const hasCoordinates = latitude !== undefined || longitude !== undefined;
    if (!address.trim() && !hasCoordinates) {
      throw new HttpsError(
        "invalid-argument",
        "Indica la dirección o marca un punto para la locación externa.",
      );
    }
    if (
      hasCoordinates &&
      (typeof latitude !== "number" ||
        typeof longitude !== "number" ||
        !Number.isFinite(latitude) ||
        !Number.isFinite(longitude) ||
        latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180)
    ) {
      throw new HttpsError(
        "invalid-argument",
        "Marca un punto válido para la locación externa.",
      );
    }
    if (typeof latitude === "number" && typeof longitude === "number") {
      parsedLocation.latitude = latitude;
      parsedLocation.longitude = longitude;
    }
  }
  return parsedLocation;
}
