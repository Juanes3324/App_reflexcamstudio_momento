import { createHash } from "node:crypto";
import { initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { FieldValue, Timestamp, getFirestore } from "firebase-admin/firestore";
import { v2 as cloudinary } from "cloudinary";
import { logger } from "firebase-functions";
import { defineSecret } from "firebase-functions/params";
import {
  CallableRequest,
  onCall,
  onRequest,
  HttpsError,
} from "firebase-functions/v2/https";
import {
  createWompiEventChecksum,
  createWompiIntegritySignature,
  matchesWompiChecksum,
} from "./payment_signature";
import { BookingLocation, parseBookingLocation } from "./booking_location";
import {
  AdminPermission,
  AdminRole,
  ROLE_PERMISSIONS,
  canAssignRole,
  requireLegacyTimeline,
  requireNonNegativeInteger,
  requireOptionalString,
  requireString,
  secureSecretMatches,
} from "./admin";

initializeApp();

const REGION = "southamerica-east1";
const db = getFirestore();
const auth = getAuth();

const wompiPublicKey = defineSecret("WOMPI_PUBLIC_KEY");
const wompiIntegritySecret = defineSecret("WOMPI_INTEGRITY_SECRET");
const wompiEventsSecret = defineSecret("WOMPI_EVENTS_SECRET");
const cloudinaryCloudName = defineSecret("CLOUDINARY_CLOUD_NAME");
const cloudinaryApiKey = defineSecret("CLOUDINARY_API_KEY");
const cloudinaryApiSecret = defineSecret("CLOUDINARY_API_SECRET");
const bootstrapAdminSecret = defineSecret("BOOTSTRAP_ADMIN_SECRET");

async function requireActiveUser(uid: string): Promise<void> {
  const [user, profile] = await Promise.all([
    auth.getUser(uid),
    db.collection("userProfiles").doc(uid).get(),
  ]);
  if (user.disabled || !profile.exists || profile.data()?.active === false) {
    throw new HttpsError(
      "permission-denied",
      "El acceso de esta cuenta está desactivado o no tiene un perfil válido.",
    );
  }
}

const services: Record<string, { title: string; price: number; category: string }> = {
  product_branding: {
    title: "Fotografía de Producto & Branding",
    price: 350000,
    category: "Fotografía",
  },
  promotional_video: {
    title: "Video Promocional & Reels",
    price: 200000,
    category: "Video",
  },
  event_coverage: {
    title: "Cobertura de Evento",
    price: 250000,
    category: "Fotografía",
  },
  fashion_lookbook: {
    title: "Lookbook & Moda Editorial",
    price: 250000,
    category: "Fotografía",
  },
};

interface BookingInput {
  bookingId: string;
  serviceIds: string[];
  extraIds: string[];
  scheduledAt: string;
  location: BookingLocation;
  logistics: string;
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function stringArray(value: unknown, field: string): string[] {
  if (
    !Array.isArray(value) ||
    value.some((entry) => typeof entry !== "string")
  ) {
    throw new HttpsError("invalid-argument", `El campo ${field} no es válido.`);
  }
  return [...new Set(value as string[])].sort();
}

function parseBookingInput(value: unknown): BookingInput {
  if (!isRecord(value) || !isRecord(value.location)) {
    throw new HttpsError("invalid-argument", "La reserva no es válida.");
  }

  const { location } = value;
  const bookingId = value.bookingId;
  const scheduledAt = value.scheduledAt;
  const address = location.address;
  const logistics = value.logistics;

  if (
    typeof bookingId !== "string" ||
    !/^[A-Za-z0-9_-]{1,128}$/.test(bookingId) ||
    typeof scheduledAt !== "string" ||
    !Number.isFinite(Date.parse(scheduledAt)) ||
    Date.parse(scheduledAt) <= Date.now() ||
    typeof address !== "string" ||
    address.length > 300 ||
    typeof logistics !== "string" ||
    logistics.length > 1000
  ) {
    throw new HttpsError("invalid-argument", "Revisa los datos de la reserva.");
  }

  return {
    bookingId,
    serviceIds: stringArray(value.serviceIds, "serviceIds"),
    extraIds: stringArray(value.extraIds, "extraIds"),
    scheduledAt,
    location: parseBookingLocation(location, address),
    logistics: logistics.trim(),
  };
}

async function calculatePrice(input: BookingInput): Promise<{
  totalAmount: number;
  depositAmount: number;
  serviceTitles: string[];
  extraTitles: string[];
}> {
  if (input.serviceIds.length === 0) {
    throw new HttpsError(
      "invalid-argument",
      "Selecciona al menos un servicio.",
    );
  }

  const serviceRefs = input.serviceIds.map((id) =>
    db.collection("services").doc(id).get(),
  );
  const serviceSnapshots = await Promise.all(serviceRefs);
  const selectedServices = serviceSnapshots.map((snapshot) => {
    const service = snapshot.data();
    if (
      !snapshot.exists ||
      service?.active !== true ||
      typeof service.title !== "string" ||
      typeof service.price !== "number"
    ) {
      throw new HttpsError(
        "invalid-argument",
        "Hay un servicio no disponible.",
      );
    }
    return { title: service.title, price: service.price };
  });

  const extraRefs = input.extraIds.map((id) =>
    db.collection("extras").doc(id).get(),
  );
  const extraSnapshots = await Promise.all(extraRefs);
  const selectedExtras = extraSnapshots.map((snapshot) => {
    const extra = snapshot.data();
    if (
      !snapshot.exists ||
      extra?.active !== true ||
      typeof extra.title !== "string" ||
      typeof extra.price !== "number"
    ) {
      throw new HttpsError(
        "invalid-argument",
        "Hay un adicional no disponible.",
      );
    }
    return { title: extra.title, price: extra.price };
  });

  const totalAmount =
    selectedServices.reduce((total, service) => total + service.price, 0) +
    selectedExtras.reduce((total, extra) => total + extra.price, 0);

  return {
    totalAmount,
    depositAmount: Math.round(totalAmount * 0.5),
    serviceTitles: selectedServices.map((service) => service.title),
    extraTitles: selectedExtras.map((extra) => extra.title),
  };
}

function makeCheckoutUrl(reference: string, amountInCents: number): string {
  const publicKey = wompiPublicKey.value();
  const integritySecret = wompiIntegritySecret.value();
  if (!publicKey || !integritySecret) {
    throw new HttpsError(
      "failed-precondition",
      "Faltan las credenciales de Wompi en Secret Manager.",
    );
  }

  const integrity = createWompiIntegritySignature(
    reference,
    amountInCents,
    "COP",
    integritySecret,
  );
  const query = new URLSearchParams({
    "public-key": publicKey,
    currency: "COP",
    "amount-in-cents": String(amountInCents),
    reference,
    "signature:integrity": integrity,
  });

  return `https://checkout.wompi.co/p/?${query.toString()}`;
}

export const createWompiCheckout = onCall(
  {
    region: REGION,
    secrets: [wompiPublicKey, wompiIntegritySecret],
  },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Inicia sesión para reservar.");
    }

    await requireActiveUser(request.auth.uid);
    const input = parseBookingInput(request.data);
    const price = await calculatePrice(input);
    const reference = `RFX-${input.bookingId}`;
    const fingerprint = createHash("sha256")
      .update(
        JSON.stringify({
          ...input,
          serviceIds: input.serviceIds,
          extraIds: input.extraIds,
        }),
      )
      .digest("hex");
    const bookingRef = db.collection("bookings").doc(input.bookingId);
    const booking = await db.runTransaction(async (transaction) => {
      const current = await transaction.get(bookingRef);
      if (current.exists) {
        const existing = current.data();
        if (
          existing?.userId !== request.auth?.uid ||
          existing?.requestFingerprint !== fingerprint ||
          existing?.payment?.status !== "pending"
        ) {
          throw new HttpsError(
            "already-exists",
            "Esta solicitud de reserva ya fue procesada.",
          );
        }
        return existing;
      }

      const amountInCents = price.depositAmount * 100;
      const data = {
        userId: request.auth?.uid,
        serviceIds: input.serviceIds,
        serviceTitles: price.serviceTitles,
        extraIds: input.extraIds,
        extraTitles: price.extraTitles,
        scheduledAt: Timestamp.fromDate(new Date(input.scheduledAt)),
        location: input.location,
        logistics: input.logistics,
        totalAmount: price.totalAmount,
        depositAmount: price.depositAmount,
        requestFingerprint: fingerprint,
        status: "pending_payment",
        createdAt: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
        payment: {
          status: "pending",
          reference,
          amountInCents,
          currency: "COP",
        },
      };
      transaction.create(bookingRef, data);
      return data;
    });

    const amountInCents = booking.payment.amountInCents as number;
    return {
      bookingId: input.bookingId,
      reference,
      checkoutUrl: makeCheckoutUrl(reference, amountInCents),
      totalAmount: booking.totalAmount,
      depositAmount: booking.depositAmount,
    };
  },
);

function readPath(value: unknown, path: string): unknown {
  return path.split(".").reduce<unknown>((current, segment) => {
    if (!isRecord(current)) return undefined;
    return current[segment];
  }, value);
}

function verifyWompiEvent(body: unknown): body is Record<string, unknown> {
  if (!isRecord(body) || !isRecord(body.signature)) return false;
  const signature = body.signature;
  if (
    !Array.isArray(signature.properties) ||
    typeof signature.timestamp !== "number" ||
    typeof signature.checksum !== "string" ||
    !/^[\da-f]{64}$/i.test(signature.checksum)
  ) {
    return false;
  }

  const propertyValues: string[] = [];
  for (const property of signature.properties) {
    if (typeof property !== "string") return false;
    const propertyValue = readPath(body.data, property);
    if (
      propertyValue === undefined ||
      propertyValue === null ||
      typeof propertyValue === "object"
    ) {
      return false;
    }
    propertyValues.push(String(propertyValue));
  }

  const expected = createWompiEventChecksum(
    propertyValues,
    signature.timestamp,
    wompiEventsSecret.value(),
  );
  return matchesWompiChecksum(expected, signature.checksum);
}

export const wompiWebhook = onRequest(
  { region: REGION, secrets: [wompiEventsSecret] },
  async (request, response) => {
    if (request.method !== "POST") {
      response.status(405).send("Method not allowed");
      return;
    }
    if (!verifyWompiEvent(request.body)) {
      response.status(401).send("Invalid Wompi signature");
      return;
    }

    const body = request.body as Record<string, unknown>;
    if (body.event !== "transaction.updated" || !isRecord(body.data)) {
      response.status(200).send("Event ignored");
      return;
    }
    const transactionData = body.data.transaction;
    if (!isRecord(transactionData)) {
      response.status(400).send("Invalid transaction");
      return;
    }

    const reference = transactionData.reference;
    const amountInCents = transactionData.amount_in_cents;
    const currency = transactionData.currency;
    const status = transactionData.status;
    if (
      typeof reference !== "string" ||
      !reference.startsWith("RFX-") ||
      typeof amountInCents !== "number" ||
      currency !== "COP" ||
      typeof status !== "string"
    ) {
      response.status(400).send("Invalid transaction fields");
      return;
    }

    const bookingId = reference.substring(4);
    const bookingRef = db.collection("bookings").doc(bookingId);
    const snapshot = await bookingRef.get();
    const booking = snapshot.data();
    if (
      !snapshot.exists ||
      booking?.payment?.reference !== reference ||
      booking?.payment?.amountInCents !== amountInCents
    ) {
      response.status(404).send("Booking not found");
      return;
    }

    const transactionId =
      typeof transactionData.id === "string" ? transactionData.id : null;
    const paymentStatus = status === "APPROVED"
      ? "approved"
      : ["DECLINED", "ERROR", "VOIDED"].includes(status)
        ? "failed"
        : "pending";

    await db.runTransaction(async (transaction) => {
      const current = await transaction.get(bookingRef);
      const currentPaymentStatus = current.data()?.payment?.status;
      if (currentPaymentStatus === "approved" && paymentStatus !== "approved") {
        return;
      }
      transaction.update(bookingRef, {
        "payment.status": paymentStatus,
        "payment.transactionId": transactionId,
        "payment.providerStatus": status,
        "payment.updatedAt": FieldValue.serverTimestamp(),
        status: paymentStatus === "approved"
          ? "paid"
          : paymentStatus === "failed"
            ? "payment_failed"
            : "pending_payment",
        updatedAt: FieldValue.serverTimestamp(),
      });
    });

    if (paymentStatus === "approved") {
      await ensureProjectFromBooking(bookingId);
    }

    response.status(200).send("Event processed");
  },
);

function configureCloudinary(): void {
  const cloudName = cloudinaryCloudName.value();
  const apiKey = cloudinaryApiKey.value();
  const apiSecret = cloudinaryApiSecret.value();
  if (!cloudName || !apiKey || !apiSecret) {
    throw new HttpsError(
      "failed-precondition",
      "Faltan las credenciales de Cloudinary en Secret Manager.",
    );
  }
  cloudinary.config({
    cloud_name: cloudName,
    api_key: apiKey,
    api_secret: apiSecret,
    secure: true,
  });
}

export const listMyGalleries = onCall(
  {
    region: REGION,
    timeoutSeconds: 120,
    secrets: [cloudinaryCloudName, cloudinaryApiKey, cloudinaryApiSecret],
  },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Inicia sesión para ver entregas.");
    }

    await requireActiveUser(request.auth.uid);
    configureCloudinary();
    const bookings = await db
      .collection("bookings")
      .where("userId", "==", request.auth.uid)
      .orderBy("createdAt", "desc")
      .limit(50)
      .get();
    const paidBookings = bookings.docs
      .filter((document) => document.data().payment?.status === "approved")
      .sort((left, right) => {
        const leftDate = left.data().createdAt?.toMillis?.() ?? 0;
        const rightDate = right.data().createdAt?.toMillis?.() ?? 0;
        return rightDate - leftDate;
      })
      .slice(0, 20);

    try {
      const galleries = await Promise.all(
        paidBookings.map(async (document) => {
          const booking = document.data();
          const tag = `booking_${document.id}`;
          const images = await cloudinary.api.resources_by_tag(tag, {
            resource_type: "image",
            type: "authenticated",
            max_results: 100,
          });
          const resources = (images.resources ?? []).map(
            (resource: { public_id: string }) => resource.public_id,
          );
          const scheduledAt = booking.scheduledAt as Timestamp | undefined;
          const serviceIds = booking.serviceIds as string[];
          const category = services[serviceIds?.[0]]?.category ?? "Fotografía";

          return {
            bookingId: document.id,
            title: (booking.serviceTitles as string[] | undefined)?.join(", ") ??
              "Entrega Reflexcam",
            category,
            scheduledAt: scheduledAt?.toDate?.().toISOString() ?? "",
            photos: resources.map((publicId: string) => ({
              url: cloudinary.url(publicId, {
                resource_type: "image",
                type: "authenticated",
                sign_url: true,
                secure: true,
              }),
            })),
          };
        }),
      );
      return { galleries };
    } catch (error) {
      logger.error("Cloudinary gallery lookup failed", error);
      throw new HttpsError(
        "unavailable",
        "No se pudieron consultar las galerías en este momento.",
      );
    }
  },
);

async function requirePermission(
  request: CallableRequest<unknown>,
  permission: AdminPermission,
): Promise<{ uid: string; role: AdminRole }> {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "Inicia sesión para continuar.");
  }

  const [user, profileSnapshot] = await Promise.all([
    auth.getUser(request.auth.uid),
    db.collection("userProfiles").doc(request.auth.uid).get(),
  ]);
  const profile = profileSnapshot.data() ?? {};
  const role = (profile.role ?? user.customClaims?.role) as
    | AdminRole
    | undefined;
  if (!role || !Object.prototype.hasOwnProperty.call(ROLE_PERMISSIONS, role)) {
    throw new HttpsError(
      "permission-denied",
      "No tienes permisos administrativos.",
    );
  }
  if (user.disabled || profile.active === false) {
    throw new HttpsError(
      "permission-denied",
      "El acceso de esta cuenta está desactivado.",
    );
  }
  if (!ROLE_PERMISSIONS[role].includes(permission)) {
    throw new HttpsError(
      "permission-denied",
      "No tienes permiso para realizar esta acción.",
    );
  }
  return { uid: user.uid, role };
}

async function writeAuditLog(
  actorUid: string,
  action: string,
  entityType: string,
  entityId: string,
  details: Record<string, unknown>,
): Promise<void> {
  await db.collection("auditLogs").add({
    actorUid,
    action,
    entityType,
    entityId,
    details,
    createdAt: FieldValue.serverTimestamp(),
  });
}

export const bootstrapSuperAdmin = onCall(
  {
    region: REGION,
    secrets: [bootstrapAdminSecret],
  },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Inicia sesión primero.");
    }
    if (!isRecord(request.data)) {
      throw new HttpsError("invalid-argument", "Datos inválidos.");
    }
    const expected = bootstrapAdminSecret.value();
    if (!expected || !secureSecretMatches(request.data.secret, expected)) {
      throw new HttpsError(
        "permission-denied",
        "El secreto de inicialización no es válido.",
      );
    }

    let pageToken: string | undefined;
    do {
      const page = await auth.listUsers(1000, pageToken);
      for (const user of page.users) {
        if (user.customClaims?.role === "super_admin") {
          throw new HttpsError(
            "failed-precondition",
            "Ya existe un superadministrador.",
          );
        }
      }
      pageToken = page.pageToken;
    } while (pageToken);

    await auth.setCustomUserClaims(request.auth.uid, {
      role: "super_admin",
      permissions: ROLE_PERMISSIONS.super_admin,
    });
    await db.collection("userProfiles").doc(request.auth.uid).set(
      {
        role: "super_admin",
        permissions: ROLE_PERMISSIONS.super_admin,
        active: true,
        updatedAt: FieldValue.serverTimestamp(),
        createdAt: FieldValue.serverTimestamp(),
      },
      { merge: true },
    );
    await writeAuditLog(
      request.auth.uid,
      "bootstrap_super_admin",
      "user",
      request.auth.uid,
      { role: "super_admin" },
    );
    return { role: "super_admin", permissions: ROLE_PERMISSIONS.super_admin };
  },
);

export const getAdminContext = onCall(
  { region: REGION },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Inicia sesión.");
    }
    const [user, profileSnapshot] = await Promise.all([
      auth.getUser(request.auth.uid),
      db.collection("userProfiles").doc(request.auth.uid).get(),
    ]);
    const profile = profileSnapshot.data() ?? {};
    const role = (profile.role ?? user.customClaims?.role) as
      | AdminRole
      | undefined;
    if (!role || !Object.prototype.hasOwnProperty.call(ROLE_PERMISSIONS, role)) {
      return { isAdmin: false, role: null, permissions: [] };
    }
    if (user.disabled || profile.active === false) {
      return { isAdmin: false, role: null, permissions: [] };
    }
    return {
      isAdmin: true,
      role,
      permissions: ROLE_PERMISSIONS[role],
    };
  },
);

export const seedExistingCatalog = onCall(
  { region: REGION },
  async (request) => {
    await requirePermission(request, "services.manage");

    const services = [
      {
        id: "product_branding",
        title: "Fotografía de Producto & Branding",
        category: "Fotografía",
        description:
          "Tomas en alta resolución para ecommerce, catálogo y redes con iluminación profesional y retoque.",
        price: 350000,
        imageUrl:
          "https://images.unsplash.com/photo-1523275335684-37898b6baf28?auto=format&fit=crop&w=1000&q=85",
        deliverable: "30 fotos retocadas",
        active: true,
      },
      {
        id: "promotional_video",
        title: "Video Promocional & Reels",
        category: "Video",
        description:
          "Producción audiovisual y reels verticales listos para tus plataformas.",
        price: 200000,
        imageUrl:
          "https://images.unsplash.com/photo-1492691527719-9d1e07e534b4?auto=format&fit=crop&w=1000&q=85",
        deliverable: "3 formatos editados",
        active: true,
      },
      {
        id: "event_coverage",
        title: "Cobertura de Evento",
        category: "Fotografía",
        description:
          "Registro documental de congresos, pasarelas y lanzamientos de producto.",
        price: 250000,
        imageUrl:
          "https://images.unsplash.com/photo-1503095396549-807759245b35?auto=format&fit=crop&w=1000&q=85",
        deliverable: "Galería digital rápida",
        active: true,
      },
      {
        id: "fashion_lookbook",
        title: "Lookbook & Moda Editorial",
        category: "Fotografía",
        description:
          "Dirección de arte, modelos y estilismo en locaciones para tu colección.",
        price: 250000,
        imageUrl:
          "https://images.unsplash.com/photo-1529139574466-a303027c1d8b?auto=format&fit=crop&w=1000&q=85",
        deliverable: "Full production pack",
        active: true,
      },
    ];

    const batch = db.batch();
    for (const service of services) {
      const ref = db.collection("services").doc(service.id);
      batch.set(
        ref,
        {
          title: service.title,
          category: service.category,
          description: service.description,
          price: service.price,
          imageUrl: service.imageUrl,
          deliverable: service.deliverable,
          active: service.active,
          createdAt: FieldValue.serverTimestamp(),
          updatedAt: FieldValue.serverTimestamp(),
        },
        { merge: true },
      );
    }
    const extras = [
      {
        id: "styling_assistant",
        title: "Asistente de estilismo",
        price: 80000,
        active: true,
      },
      {
        id: "extra_lighting",
        title: "Iluminación extra",
        price: 50000,
        active: true,
      },
      {
        id: "express_delivery",
        title: "Entrega express",
        price: 70000,
        active: true,
      },
    ];
    for (const extra of extras) {
      batch.set(
        db.collection("extras").doc(extra.id),
        {
          title: extra.title,
          price: extra.price,
          active: extra.active,
          createdAt: FieldValue.serverTimestamp(),
          updatedAt: FieldValue.serverTimestamp(),
        },
        { merge: true },
      );
    }
    await batch.commit();
    await writeAuditLog(
      request.auth!.uid,
      "seed_existing_catalog",
      "catalog",
      "services",
      { count: services.length },
    );
    return { count: services.length };
  },
);

export const manageService = onCall(
  { region: REGION },
  async (request) => {
    const actor = await requirePermission(request, "services.manage");
    if (!isRecord(request.data)) {
      throw new HttpsError("invalid-argument", "Datos inválidos.");
    }
    const action = request.data.action;
    if (
      action !== "create" &&
      action !== "update" &&
      action !== "delete" &&
      action !== "set_active"
    ) {
      throw new HttpsError("invalid-argument", "Acción no válida.");
    }

    const requestedId =
      request.data.id === undefined ? undefined : requireOptionalString(
        request.data.id,
        "id",
        128,
      );
    if (action === "create" || action === "delete" || action === "set_active") {
      if (!requestedId) {
        throw new HttpsError("invalid-argument", "El identificador es requerido.");
      }
    }
    const id =
      requestedId ??
      db.collection("services").doc().id;
    if (!/^[A-Za-z0-9_-]{1,128}$/.test(id)) {
      throw new HttpsError("invalid-argument", "El identificador no es válido.");
    }
    const ref = db.collection("services").doc(id);

    if (action === "delete") {
      const bookingQuery = await db
        .collection("bookings")
        .where("serviceIds", "array-contains", id)
        .limit(1)
        .get();
      if (!bookingQuery.empty) {
        throw new HttpsError(
          "failed-precondition",
          "El servicio está asociado a reservas y no puede eliminarse.",
        );
      }
      await ref.delete();
      await writeAuditLog(actor.uid, "delete_service", "service", id, {});
      return { id };
    }

    if (action === "set_active") {
      if (typeof request.data.active !== "boolean") {
        throw new HttpsError("invalid-argument", "Estado activo no válido.");
      }
      await ref.set(
        {
          active: request.data.active,
          updatedAt: FieldValue.serverTimestamp(),
        },
        { merge: true },
      );
      await writeAuditLog(
        actor.uid,
        "set_service_active",
        "service",
        id,
        { active: request.data.active },
      );
      return { id, active: request.data.active };
    }

    const title = requireString(request.data.title, "title", 180);
    const category = requireString(request.data.category, "category", 100);
    const description = requireString(
      request.data.description,
      "description",
      2000,
    );
    const price = requireNonNegativeInteger(request.data.price, "price");
    const imageUrl = requireOptionalString(
      request.data.imageUrl,
      "imageUrl",
      2000,
    );
    const deliverable = requireOptionalString(
      request.data.deliverable,
      "deliverable",
      500,
    );
    const active =
      typeof request.data.active === "boolean" ? request.data.active : true;

    const existing = await ref.get();
    if (action === "create" && existing.exists) {
      throw new HttpsError(
        "already-exists",
        "Ya existe un servicio con ese identificador.",
      );
    }
    if (action === "update" && !existing.exists) {
      throw new HttpsError("not-found", "El servicio no existe.");
    }

    await ref.set(
      {
        title,
        category,
        description,
        price,
        imageUrl: imageUrl ?? "",
        deliverable: deliverable ?? "",
        active,
        createdAt: action === "create"
          ? FieldValue.serverTimestamp()
          : existing.data()?.createdAt ?? FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true },
    );
    await writeAuditLog(
      actor.uid,
      action === "create" ? "create_service" : "update_service",
      "service",
      id,
      { title, category, price, active },
    );
    return { id };
  },
);

export const listAdminServices = onCall(
  { region: REGION },
  async (request) => {
    await requirePermission(request, "services.manage");
    const snapshot = await db
      .collection("services")
      .orderBy("title")
      .get();
    return {
      services: snapshot.docs.map((document) => ({
        id: document.id,
        ...document.data(),
      })),
    };
  },
);

export const listAdminUsers = onCall(
  { region: REGION },
  async (request) => {
    await requirePermission(request, "users.manage");
    const result = await auth.listUsers(1000);
    const profiles = await db
      .collection("userProfiles")
      .get();
    const profileMap = new Map(
      profiles.docs.map((document) => [document.id, document.data()]),
    );
    return {
      users: result.users.map((user) => {
        const profile = profileMap.get(user.uid) ?? {};
        return {
          uid: user.uid,
          email: user.email ?? "",
          displayName: user.displayName ?? "",
          phoneNumber: user.phoneNumber ?? "",
          disabled: user.disabled,
          role: (profile.role as string | undefined) ??
            (user.customClaims?.role as string | undefined) ??
            "customer",
          permissions:
            (profile.permissions as string[] | undefined) ??
            (user.customClaims?.permissions as string[] | undefined) ??
            [],
          createdAt: user.metadata.creationTime ?? "",
          lastSignInAt: user.metadata.lastSignInTime ?? "",
        };
      }),
    };
  },
);

export const setUserAdminRole = onCall(
  { region: REGION },
  async (request) => {
    const actor = await requirePermission(request, "users.manage");
    if (!isRecord(request.data)) {
      throw new HttpsError("invalid-argument", "Datos inválidos.");
    }
    const uid = requireString(request.data.uid, "uid", 128);
    const role = request.data.role;
    if (
      typeof role !== "string" ||
      (role !== "customer" &&
        !Object.prototype.hasOwnProperty.call(ROLE_PERMISSIONS, role))
    ) {
      throw new HttpsError("invalid-argument", "Rol no válido.");
    }
    if (uid === actor.uid) {
      throw new HttpsError(
        "failed-precondition",
        "No puedes modificar tus propios privilegios.",
      );
    }

    const target = await auth.getUser(uid);
    const targetProfile = await db.collection("userProfiles").doc(uid).get();
    const targetRole = targetProfile.data()?.role ?? target.customClaims?.role ?? "customer";
    if (!canAssignRole(actor.role, role as AdminRole | "customer", targetRole)) {
      throw new HttpsError(
        "permission-denied",
        "No tienes permiso para asignar o modificar ese rol.",
      );
    }
    const permissions =
      role === "customer"
        ? []
        : ROLE_PERMISSIONS[role as AdminRole];
    await auth.setCustomUserClaims(uid, { role, permissions });
    await db.collection("userProfiles").doc(uid).set(
      {
        role,
        permissions,
        active: !target.disabled,
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true },
    );
    await writeAuditLog(actor.uid, "set_user_role", "user", uid, { role });
    return { uid, role };
  },
);

export const setUserAccountActive = onCall(
  { region: REGION },
  async (request) => {
    const actor = await requirePermission(request, "users.manage");
    if (!isRecord(request.data)) {
      throw new HttpsError("invalid-argument", "Datos inválidos.");
    }
    const uid = requireString(request.data.uid, "uid", 128);
    if (uid === actor.uid) {
      throw new HttpsError(
        "failed-precondition",
        "No puedes desactivar tu propia cuenta desde este panel.",
      );
    }
    if (typeof request.data.active !== "boolean") {
      throw new HttpsError("invalid-argument", "Estado no válido.");
    }
    const targetProfile = await db.collection("userProfiles").doc(uid).get();
    if (
      actor.role !== "super_admin" &&
      ["super_admin", "admin", "user_manager"].includes(
        targetProfile.data()?.role as string,
      )
    ) {
      throw new HttpsError(
        "permission-denied",
        "No tienes permiso para cambiar el acceso de ese rol.",
      );
    }
    await auth.updateUser(uid, { disabled: !request.data.active });
    await db.collection("userProfiles").doc(uid).set(
      {
        active: request.data.active,
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true },
    );
    await writeAuditLog(
      actor.uid,
      "set_user_active",
      "user",
      uid,
      { active: request.data.active },
    );
    return { uid, active: request.data.active };
  },
);

const DEFAULT_PROJECT_PHASES = [
  "Solicitud recibida",
  "Cotización y propuesta",
  "Aprobación del cliente",
  "Planificación del proyecto",
  "Producción o ejecución",
  "Edición y postproducción",
  "Revisión y ajustes",
  "Entrega final",
  "Proyecto finalizado",
];

async function ensureProjectFromBooking(
  bookingId: string,
): Promise<Record<string, unknown>> {
  const ref = db.collection("projects").doc(bookingId);
  const existing = await ref.get();
  if (existing.exists) return { id: existing.id, ...existing.data() };

  const booking = await db.collection("bookings").doc(bookingId).get();
  if (!booking.exists) {
    throw new HttpsError("not-found", "La reserva no existe.");
  }
  const data = booking.data() ?? {};
  const initialPhaseTimestamp = Timestamp.now();
  const phases = DEFAULT_PROJECT_PHASES.map((title, index) => ({
    id: `phase_${index + 1}`,
    title,
    description: "",
    order: index + 1,
    status: index === 0 ? "in_progress" : "pending",
    updatedAt: index === 0 ? initialPhaseTimestamp : null,
  }));
  const project = {
    bookingId,
    clientUid: data.userId as string,
    title:
      (data.serviceTitles as string[] | undefined)?.join(", ") ??
      "Proyecto Reflexcam",
    status: "active",
    currentPhaseId: "phase_1",
    phases,
    createdAt: FieldValue.serverTimestamp(),
    updatedAt: FieldValue.serverTimestamp(),
  };
  await ref.set(project);
  const created = await ref.get();
  return { id: created.id, ...created.data() };
}

export const listAdminProjects = onCall(
  { region: REGION },
  async (request) => {
    await requirePermission(request, "projects.manage");
    const bookings = await db
      .collection("bookings")
      .orderBy("createdAt", "desc")
      .limit(100)
      .get();
    const projects = [];
    for (const booking of bookings.docs) {
      if (booking.data().payment?.status !== "approved") continue;
      projects.push(await ensureProjectFromBooking(booking.id));
    }
    return { projects };
  },
);

export const configureProjectPhases = onCall(
  { region: REGION },
  async (request) => {
    const actor = await requirePermission(request, "projects.manage");
    if (!isRecord(request.data)) {
      throw new HttpsError("invalid-argument", "Datos inválidos.");
    }
    const projectId = requireString(request.data.projectId, "projectId", 128);
    if (!Array.isArray(request.data.phases) || request.data.phases.length === 0) {
      throw new HttpsError(
        "invalid-argument",
        "Debes agregar al menos una fase.",
      );
    }
    const ref = db.collection("projects").doc(projectId);
    let snapshot = await ref.get();
    if (!snapshot.exists) {
      await ensureProjectFromBooking(projectId);
      snapshot = await ref.get();
    }
    if (!snapshot.exists || !snapshot.updateTime) {
      throw new HttpsError("not-found", "El proyecto no existe.");
    }
    requireLegacyTimeline(snapshot.data() ?? {});
    const existingPhases = (snapshot.data()?.phases ?? []) as
      Record<string, unknown>[];
    const existingById = new Map(
      existingPhases.map((phase) => [phase.id, phase]),
    );
    const phases = request.data.phases.map((value, index) => {
      if (!isRecord(value)) {
        throw new HttpsError("invalid-argument", "Fase no válida.");
      }
      const id = requireString(value.id ?? `phase_${index + 1}`, "phase id", 128);
      const existing = existingById.get(id);
      const existingStatus = existing?.status;
      return {
        id,
        title: requireString(value.title, "phase title", 180),
        description: requireOptionalString(
          value.description,
          "phase description",
          1000,
        ) ?? "",
        order: index + 1,
        status:
          existingStatus === "pending" ||
            existingStatus === "in_progress" ||
            existingStatus === "completed"
            ? existingStatus
            : "pending",
        updatedAt: existing?.updatedAt ?? null,
        ...(existing?.completedAt
          ? { completedAt: existing.completedAt }
          : {}),
      };
    });
    if (new Set(phases.map((phase) => phase.id)).size !== phases.length) {
      throw new HttpsError(
        "invalid-argument",
        "Los identificadores de las fases deben ser únicos.",
      );
    }
    const currentPhaseId =
      typeof snapshot.data()?.currentPhaseId === "string" &&
        phases.some(
          (phase) =>
            phase.id === snapshot.data()?.currentPhaseId &&
            phase.status !== "completed",
        )
        ? snapshot.data()!.currentPhaseId as string
        : phases.find((phase) => phase.status !== "completed")?.id;
    for (const phase of phases) {
      if (phase.status === "in_progress" && phase.id !== currentPhaseId) {
        phase.status = "pending";
      }
    }
    if (currentPhaseId) {
      const current = phases.find((phase) => phase.id === currentPhaseId);
      if (current && current.status !== "in_progress") {
        current.status = "in_progress";
        current.updatedAt = Timestamp.now();
      }
    }
    await ref.update({
      phases,
      currentPhaseId: currentPhaseId ?? "",
      status: phases.every((phase) => phase.status === "completed")
        ? "completed"
        : "active",
      updatedAt: FieldValue.serverTimestamp(),
    }, { lastUpdateTime: snapshot.updateTime });
    await writeAuditLog(
      actor.uid,
      "configure_project_phases",
      "project",
      projectId,
      { count: phases.length },
    );
    return { projectId, phases };
  },
);

export const updateProjectPhase = onCall(
  { region: REGION },
  async (request) => {
    const actor = await requirePermission(request, "projects.manage");
    if (!isRecord(request.data)) {
      throw new HttpsError("invalid-argument", "Datos inválidos.");
    }
    const projectId = requireString(request.data.projectId, "projectId", 128);
    const phaseId = requireString(request.data.phaseId, "phaseId", 128);
    const status = request.data.status;
    if (
      status !== "pending" &&
      status !== "in_progress" &&
      status !== "completed"
    ) {
      throw new HttpsError("invalid-argument", "Estado de fase no válido.");
    }
    const observation =
      requireOptionalString(request.data.observation, "observation", 2000) ??
      "";
    const ref = db.collection("projects").doc(projectId);
    await db.runTransaction(async (transaction) => {
      const snapshot = await transaction.get(ref);
      if (!snapshot.exists) {
        throw new HttpsError("not-found", "El proyecto no existe.");
      }
      const project = snapshot.data() ?? {};
      requireLegacyTimeline(project);
      const phases = Array.isArray(project.phases)
        ? (project.phases as Record<string, unknown>[])
        : [];
      const phaseIndex = phases.findIndex((phase) => phase.id === phaseId);
      if (phaseIndex < 0) {
        throw new HttpsError("not-found", "La fase no existe.");
      }
      const previousStatus =
        typeof phases[phaseIndex].status === "string"
          ? phases[phaseIndex].status
          : "pending";

      const phaseTimestamp = Timestamp.now();
      phases[phaseIndex] = {
        ...phases[phaseIndex],
        status,
        updatedAt: phaseTimestamp,
        ...(status === "completed"
          ? { completedAt: phaseTimestamp }
          : {}),
      };

      let currentPhaseId =
        typeof project.currentPhaseId === "string"
          ? project.currentPhaseId
          : phases[0]?.id;
      if (status === "in_progress") {
        currentPhaseId = phaseId;
      } else if (status === "completed") {
        const next = phases
          .slice(phaseIndex + 1)
          .find((phase) => phase.status !== "completed");
        if (next) {
          currentPhaseId = next.id as string;
          next.status = "in_progress";
          next.updatedAt = phaseTimestamp;
        } else {
          currentPhaseId = phaseId;
        }
      }

      transaction.update(ref, {
        phases,
        currentPhaseId,
        status: currentPhaseId === phaseId &&
            status === "completed" &&
            phaseIndex === phases.length - 1
          ? "completed"
          : "active",
        updatedAt: FieldValue.serverTimestamp(),
      });

      const historyRef = ref.collection("history").doc();
      transaction.create(historyRef, {
        phaseId,
        phaseTitle:
          typeof phases[phaseIndex].title === "string"
            ? phases[phaseIndex].title
            : "",
        previousStatus,
        status,
        observation,
        actorUid: actor.uid,
        createdAt: FieldValue.serverTimestamp(),
      });
    });
    await writeAuditLog(actor.uid, "update_project_phase", "project", projectId, {
      phaseId,
      status,
      observation,
    });
    return { projectId, phaseId, status };
  },
);

export const getAdminProjectHistory = onCall(
  { region: REGION },
  async (request) => {
    await requirePermission(request, "projects.manage");
    if (!isRecord(request.data)) {
      throw new HttpsError("invalid-argument", "Datos inválidos.");
    }
    const projectId = requireString(request.data.projectId, "projectId", 128);
    const projectRef = db.collection("projects").doc(projectId);
    const project = await projectRef.get();
    if (!project.exists) {
      throw new HttpsError("not-found", "El proyecto no existe.");
    }
    const history = await projectRef
      .collection("history")
      .orderBy("createdAt", "desc")
      .limit(200)
      .get();
    return {
      project: { id: project.id, ...project.data() },
      history: history.docs.map((document) => ({
        id: document.id,
        ...document.data(),
      })),
    };
  },
);
