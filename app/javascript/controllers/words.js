// How the console's search fields match what is typed against an entry.

const flatten = (text) =>
  text.toLowerCase().normalize('NFD').replace(/\p{Diacritic}/gu, '')

// The words of an entry: anything that is neither letter nor digit separates,
// so a code in brackets — « (AT) » — is searched for as a word.
export const words = (text) => flatten(text).split(/[^\p{L}\p{N}]+/u).filter(Boolean)

// Each term typed must begin a word of the entry. Searched anywhere in the
// text, the two letters of a country code would turn up in half the wordings —
// « AT » inside « certificat ».
export const matches = (found, terms) =>
  terms.every((term) => found.some((word) => word.startsWith(term)))
