// SSM (Companies Commission of Malaysia) registration number checks.
//
//   New format (since Oct 2019, given to every entity, old ones too):
//     12 digits  YYYY TT NNNNNN
//       YYYY  year of registration (not in the future)
//       TT    entity type: 01 local company, 02 foreign company,
//             03 business (sole proprietor / partnership), 04 local LLP,
//             05 foreign LLP, 06 professional LLP
//   Old format:
//     digits + check letter, e.g. 002567631-M (company), 001234567-A
//     or two letters + digits + letter, e.g. SA0123456-X (Sarawak)

const ENTITY_TYPES = {
  '01': 'Local company',
  '02': 'Foreign company',
  '03': 'Business',
  '04': 'Local LLP',
  '05': 'Foreign LLP',
  '06': 'Professional LLP',
};

const FORMAT_HINT = 'An SSM number looks like 202201048821 (new) or 002567631-M (old).';

// Returns { ok: true, normalized, format, entityType } or { ok: false, reason }.
const checkSsm = (value, now = new Date()) => {
  const raw = String(value || '').toUpperCase().replace(/\s/g, '');
  const compact = raw.replace(/[^A-Z0-9]/g, '');
  if (!compact) return { ok: false, reason: FORMAT_HINT };

  if (/^\d{12}$/.test(compact)) {
    const year = Number(compact.slice(0, 4));
    const type = compact.slice(4, 6);
    if (year < 1900 || year > now.getFullYear()) {
      return {
        ok: false,
        reason: `The first 4 digits of a new SSM number are the year of registration. "${year}" is not possible.`,
      };
    }
    if (!ENTITY_TYPES[type]) {
      return {
        ok: false,
        reason: `Digits 5-6 of a new SSM number are the entity type (01-06). "${type}" is not valid.`,
      };
    }
    return { ok: true, normalized: compact, format: 'new', entityType: ENTITY_TYPES[type] };
  }

  let m = compact.match(/^(\d{1,12})([A-Z])$/);
  if (m) return { ok: true, normalized: `${m[1]}-${m[2]}`, format: 'old', entityType: null };

  m = compact.match(/^([A-Z]{2})(\d{6,8})([A-Z])$/);
  if (m) return { ok: true, normalized: `${m[1]}${m[2]}-${m[3]}`, format: 'old', entityType: null };

  return { ok: false, reason: FORMAT_HINT };
};

// Key used to compare / hash SSM numbers: letters and digits only, leading
// zeros dropped (people type 2567631-M for 002567631-M).
const ssmKey = (value) =>
  String(value || '')
    .toUpperCase()
    .replace(/[^A-Z0-9]/g, '')
    .replace(/^0+/, '');

module.exports = { checkSsm, ssmKey, ENTITY_TYPES };
