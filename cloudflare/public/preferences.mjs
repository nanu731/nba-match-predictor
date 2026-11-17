const KEY='nba-view-preferences-v1';
export function readPreferences(storage) {
  try {
    const value=JSON.parse((storage??globalThis.localStorage).getItem(KEY))??{};
    return {model:value.model==='team'?'team':'darko',team:/^(all|favorites|\d{1,3})$/.test(value.team)?value.team:'all',
      favorites:Array.isArray(value.favorites)?[...new Set(value.favorites.filter(id=>typeof id==='string'&&/^\d{1,3}$/.test(id)))].slice(0,30):[]};
  } catch {return {model:'darko',team:'all',favorites:[]};}
}
export function savePreferences(value,storage) {
  try {(storage??globalThis.localStorage).setItem(KEY,JSON.stringify(value));return true;} catch {return false;}
}
