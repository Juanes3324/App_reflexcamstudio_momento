const { createHash } = require('node:crypto');

const DAY_MS = 24 * 60 * 60 * 1000;
const COLOMBIA_OFFSET_MS = 5 * 60 * 60 * 1000;

class CalendarError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

function monthRange(month) {
  if (!/^\d{4}-(0[1-9]|1[0-2])$/.test(month)) {
    throw new CalendarError(400, 'El mes no es válido.');
  }
  const [year, monthNumber] = month.split('-').map(Number);
  if (year < 2020 || year > 2100) {
    throw new CalendarError(400, 'El mes está fuera del rango permitido.');
  }
  const start = Date.UTC(year, monthNumber - 1, 1) + COLOMBIA_OFFSET_MS;
  const end = Date.UTC(year, monthNumber, 1) + COLOMBIA_OFFSET_MS;
  return { start, end };
}

function dayOf(timestamp) {
  return new Date(timestamp - COLOMBIA_OFFSET_MS).toISOString().slice(0, 10);
}

function dayRange(day) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(day)) {
    throw new CalendarError(400, 'La fecha no es válida.');
  }
  const start = Date.parse(`${day}T05:00:00Z`);
  if (!Number.isFinite(start) || dayOf(start) !== day) {
    throw new CalendarError(400, 'La fecha no es válida.');
  }
  return { start, end: start + DAY_MS };
}

function busyDays(month, busy) {
  const { start, end } = monthRange(month);
  const days = new Set();
  for (const interval of busy) {
    const from = Date.parse(interval.start);
    const to = Date.parse(interval.end);
    if (!Number.isFinite(from) || !Number.isFinite(to) || to <= from) {
      throw new Error('Google Calendar devolvió un intervalo inválido.');
    }
    for (let day = start; day < end; day += DAY_MS) {
      if (from < day + DAY_MS && to > day) days.add(dayOf(day));
    }
  }
  return days;
}

function eventId(requestId) {
  return `rc${createHash('sha256').update(requestId).digest('hex')}`;
}

module.exports = { CalendarError, monthRange, dayOf, dayRange, busyDays, eventId };
