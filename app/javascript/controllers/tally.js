// A count said from the plural forms the server rendered (`TallyHelper`),
// `COUNT` standing for the number.
export const say = (forms, count) => (forms[count] || forms.other).replace('COUNT', count)
