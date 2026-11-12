// Presentation fallback only: saved picks and model-specific archives stay separate.
export function selectForecast(row,slate,preferred,now) {
  const observed=Date.parse(slate?.schedule?.retrieved_at);
  if(slate?.schedule?.stale||!Number.isFinite(observed)||observed>now||now-observed>=1200000||
    row.completed||row.status!=='STATUS_SCHEDULED'||!(Date.parse(row.tipoff_utc)>now)) return null;
  const usable=(value,expiry)=>Number.isFinite(expiry)&&expiry>now&&(value?.available||value?.score?.available);
  if(preferred==='darko'&&usable(row.darko_prediction,row.darko_prediction?.valid_until))
    return {result:row.darko_prediction,model:'darko',fallback:false};
  const team=row.injury_prediction?.injuries?.valid_until>now?row.injury_prediction:row.prediction;
  if(usable(team,slate.team_valid_until)) return {result:team,model:'team',fallback:preferred==='darko'};
  return null;
}
