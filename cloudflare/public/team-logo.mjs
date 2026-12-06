// The local artwork uses the same team IDs as ESPN's NBA schedule.
export function teamLogo(id) {
  if (!/^(?:[1-9]|[12]\d|30)$/.test(id)) return '';
  return `<img class="team-logo" src="/team-logos/${id}.png" width="28" height="28" loading="lazy" decoding="async" alt="">`;
}
