// Apply appearance before the stylesheet paints; storage is optional.
(() => {
  const key='nba-appearance',choices=['light','dark','system'];
  const system=matchMedia('(prefers-color-scheme: dark)');
  let choice='system';
  try {const saved=localStorage.getItem(key);if(choices.includes(saved)) choice=saved;} catch {}
  function apply() {
    const dark=choice==='dark'||(choice==='system'&&system.matches);
    document.documentElement.dataset.theme=dark?'dark':'light';
    document.querySelector('meta[name="theme-color"]').content=dark?'#111b26':'#f7f5f0';
    const control=document.getElementById('appearance');
    if(control) control.value=choice;
  }
  apply();
  system.addEventListener('change',()=>{if(choice==='system') apply();});
  document.addEventListener('DOMContentLoaded',()=>{
    const control=document.getElementById('appearance');
    control.value=choice;
    control.addEventListener('change',()=>{
      choice=choices.includes(control.value)?control.value:'system';apply();
      try {localStorage.setItem(key,choice);} catch {}
    });
  });
  addEventListener('storage',event=>{
    if(event.key===key||event.key===null) {choice=choices.includes(event.newValue)?event.newValue:'system';apply();}
  });
})();
