// Logistics & Escrow Fee for delivery orders. The seller delivers with their
// own vehicle (set on the listing), so the fee goes to the seller minus
// SwkHarvest's escrow fee (ESCROW_FEE below; online payments only).
//   fee = base fare of the seller's vehicle (covers the first 5 km)
//       + RM 1 for every started km after the first 5 km (road distance)
//       + the additional services the buyer picked.
// Self-pickup orders pay no fee.
// The server always works the fee out itself; it never trusts a fee sent by the app.

const VEHICLES = [
  { id: 'motorcycle', label: 'Motorcycle', baseFare: 5 },
  { id: 'car', label: 'Car', baseFare: 10 },
  { id: 'pickup', label: '4x4 Pickup', baseFare: 25 },
  { id: 'van', label: 'Van', baseFare: 40 },
  { id: 'lorry', label: '1-ton Lorry', baseFare: 80 },
];

const SERVICES = [
  { id: 'loading', label: 'Loading help', price: 10 },
  { id: 'helper', label: 'Extra helper', price: 20 },
];

const FREE_KM = 5;
const PER_KM = 1;
// SwkHarvest's cut of a delivery fee, in RM, for online (escrow) payments.
// Cash orders are paid straight to the seller, so nothing is deducted.
const ESCROW_FEE = 2;
const isVehicle = (id) => VEHICLES.some((v) => v.id === id);

// Public road routing (OSRM). Override with OSRM_URL in backend/.env to use
// your own server. The free demo server is fine for testing, not for production.
const OSRM_URL = process.env.OSRM_URL || 'https://router.project-osrm.org';
const ROUTE_TIMEOUT_MS = 6000;
// Used only if the routing service can't be reached: straight-line km times
// this factor approximates road distance.
const ROAD_FACTOR = 1.3;

const round2 = (n) => Math.round(n * 100) / 100;

const isCoord = (lat, lng) =>
  lat != null && lng != null && lat !== '' && lng !== '' &&
  Number.isFinite(Number(lat)) && Number.isFinite(Number(lng)) &&
  Math.abs(Number(lat)) <= 90 && Math.abs(Number(lng)) <= 180;

const straightLineKm = (a, b) => {
  const rad = (d) => (d * Math.PI) / 180;
  const dLat = rad(b.lat - a.lat);
  const dLng = rad(b.lng - a.lng);
  const h = Math.sin(dLat / 2) ** 2 + Math.cos(rad(a.lat)) * Math.cos(rad(b.lat)) * Math.sin(dLng / 2) ** 2;
  return 2 * 6371 * Math.asin(Math.sqrt(h));
};

// Driving distance in km between two { lat, lng } points.
// Returns { km, source: 'road' | 'estimate' }.
const roadDistanceKm = async (from, to) => {
  try {
    const url = `${OSRM_URL}/route/v1/driving/${from.lng},${from.lat};${to.lng},${to.lat}?overview=false`;
    const res = await fetch(url, { signal: AbortSignal.timeout(ROUTE_TIMEOUT_MS) });
    const data = await res.json();
    if (res.ok && data.code === 'Ok' && data.routes && data.routes.length) {
      return { km: round2(data.routes[0].distance / 1000), source: 'road' };
    }
    throw new Error(data.message || data.code || `HTTP ${res.status}`);
  } catch (error) {
    console.warn('Road distance lookup failed, using estimate:', error.message);
    return { km: round2(straightLineKm(from, to) * ROAD_FACTOR), source: 'estimate' };
  }
};

class FareError extends Error {}

// Works out the fee for a delivery from the seller's farm pin to the buyer's pin.
// Throws FareError (with a message for the buyer) when the input is not usable.
const quoteDelivery = async ({ from, to, vehicle, services }) => {
  const v = VEHICLES.find((x) => x.id === vehicle);
  if (!v) throw new FareError('This seller has not set their delivery vehicle yet, so delivery cannot be priced');
  if (!from || !isCoord(from.lat, from.lng)) {
    throw new FareError('This seller has not set their farm location on the map yet, so delivery cannot be priced');
  }
  if (!to || !isCoord(to.lat, to.lng)) {
    throw new FareError('Please select your delivery location on the map so the distance can be worked out');
  }

  const picked = [...new Set(Array.isArray(services) ? services.map(String) : [])];
  const unknown = picked.filter((id) => !SERVICES.some((s) => s.id === id));
  if (unknown.length) throw new FareError(`Unknown service: ${unknown.join(', ')}`);
  const chosen = SERVICES.filter((s) => picked.includes(s.id));

  const distance = await roadDistanceKm(
    { lat: Number(from.lat), lng: Number(from.lng) },
    { lat: Number(to.lat), lng: Number(to.lng) }
  );
  const extraKm = Math.max(0, Math.ceil(distance.km - FREE_KM));
  const mileageFee = extraKm * PER_KM;
  const servicesFee = chosen.reduce((sum, s) => sum + s.price, 0);

  return {
    vehicle: v.id,
    vehicleLabel: v.label,
    baseFare: v.baseFare,
    distanceKm: distance.km,
    distanceSource: distance.source,
    extraKm,
    mileageFee,
    services: chosen.map((s) => ({ id: s.id, label: s.label, price: s.price })),
    servicesFee,
    total: round2(v.baseFare + mileageFee + servicesFee),
  };
};

const deliveryOptions = () => ({ vehicles: VEHICLES, services: SERVICES, freeKm: FREE_KM, perKm: PER_KM, escrowFee: ESCROW_FEE });

module.exports = { quoteDelivery, deliveryOptions, FareError, isCoord, isVehicle, ESCROW_FEE };
