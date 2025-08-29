/* NUI Job Creator – app.js
   - Přehledné NUI pro /jobcreate
   - Sekce: Základ, Grades, Garáže, Sklady, Osobní sklady, Akce, NPC
   - Podpora dynamických cílů pro NPC (sklady/garáže/akce/whitelist vozidel)
*/

let TOKEN = null;
let jobResources = { storages: [], garages: [], actions: [], vehicles: [] };
let npcPresets = [];

const qs = (sel, root = document) => root.querySelector(sel);
const qsa = (sel, root = document) => [...root.querySelectorAll(sel)];

function fetchNUI(name, data) {
  return fetch(`https://${GetParentResourceName()}/${name}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json; charset=UTF-8' },
    body: JSON.stringify(data || {})
  }).then(r => r.json()).catch(() => ({}));
}

function numberOr(val, fallback) {
  const n = Number(val);
  return Number.isFinite(n) ? n : fallback;
}

/* =============== BOOTSTRAP =============== */

window.addEventListener('message', (e) => {
  const data = e.data || {};
  if (data.action === 'open') {
    TOKEN = data.token;
    npcPresets = Array.isArray(data.npcPresets) ? data.npcPresets : [];
    ensureNpcPresetDatalist();
    openUI();
    resetForm();
  }
});

window.addEventListener('keydown', (e) => {
  if (e.key === 'Escape') closeUI();
});

/* =============== UI OPEN/CLOSE =============== */

function openUI() {
  qs('#app').classList.remove('hidden');
}

function closeUI() {
  qs('#app').classList.add('hidden');
  fetchNUI('close', {});
}

/* =============== ELEMENTS & EVENTS =============== */

qs('#closeBtn').addEventListener('click', closeUI);
qs('#addGrade').addEventListener('click', addGradeBlock);
qs('#addAction').addEventListener('click', () => {
  getCoords().then(coords => addActionBlock(coords));
});
qs('#addNpc').addEventListener('click', () => {
  getCoords().then(coords => addNpcBlock(coords));
});
qs('#saveBtn').addEventListener('click', onSave);
qs('#refreshRes').addEventListener('click', loadResourcesForCurrentJob);

// tlačítka „+ Přidat z pozice“ u garáží/skladů/osobních skladů
qsa('.btn.pick').forEach(btn => {
  btn.addEventListener('click', () => {
    getCoords().then(coords => addCoordBlock(btn.dataset.block, coords));
  });
});

/* =============== HELPERS =============== */

function getCoords() {
  return fetchNUI('getCoords', {}).then(coords => coords || { x: 0, y: 0, z: 0, h: 0 });
}

function optionsHtml(list, valueKey = 'id', labelKey = 'label') {
  return (list || []).map(it => `<option value="${it[valueKey]}">${it[labelKey]}</option>`).join('');
}

function ensureNpcPresetDatalist() {
  let dl = qs('#npc-presets');
  if (!dl) {
    dl = document.createElement('datalist');
    dl.id = 'npc-presets';
    document.body.appendChild(dl);
  }
  dl.innerHTML = (npcPresets || []).map(m => `<option value="${m}"></option>`).join('');
}

function makeRemoveButton(onClick) {
  const btn = document.createElement('button');
  btn.type = 'button';
  btn.className = 'btn secondary';
  btn.style.float = 'right';
  btn.textContent = 'Odstranit';
  btn.addEventListener('click', onClick);
  return btn;
}

/* =============== RESET FORM =============== */

function resetForm() {
  qs('#jobName').value = '';
  qs('#jobLabel').value = '';
  qs('#grades').innerHTML = '';
  qs('#garages').innerHTML = '';
  qs('#storages').innerHTML = '';
  qs('#pstorages').innerHTML = '';
  qs('#actions').innerHTML = '';
  qs('#npcs').innerHTML = '';
  jobResources = { storages: [], garages: [], actions: [], vehicles: [] };

  // Předvyplníme pár grade řádků
  addGradeBlock(0, 'Učeň', 0);
  addGradeBlock(1, 'Pracovník', 200);
  addGradeBlock(2, 'Šéf', 500);
}

/* =============== GRADES =============== */

function addGradeBlock(gradeVal = 0, labelVal = '', salaryVal = 0) {
  const wrap = document.createElement('div');
  wrap.className = 'block';
  wrap.innerHTML = `
    <div class="row3">
      <div>
        <label>Grade</label>
        <input class="g-grade" type="number" min="0" max="20" value="${gradeVal}"/>
      </div>
      <div>
        <label>Label</label>
        <input class="g-label" placeholder="Šéf / Pracovník" value="${labelVal}"/>
      </div>
      <div>
        <label>Salary</label>
        <input class="g-salary" type="number" min="0" max="100000" value="${salaryVal}"/>
      </div>
    </div>
  `;
  wrap.appendChild(makeRemoveButton(() => wrap.remove()));
  qs('#grades').appendChild(wrap);
}

/* =============== COORD BLOCKS (GARAGES/STORAGES/PERSONAL) =============== */

function coordBlockHtml(coords) {
  const x = coords?.x ?? 0, y = coords?.y ?? 0, z = coords?.z ?? 0, h = coords?.h ?? 0;
  return `
    <div class="row">
      <div><label>X</label><input class="c-x" type="number" step="0.001" value="${x.toFixed ? x.toFixed(3) : x}"/></div>
      <div><label>Y</label><input class="c-y" type="number" step="0.001" value="${y.toFixed ? y.toFixed(3) : y}"/></div>
    </div>
    <div class="row">
      <div><label>Z</label><input class="c-z" type="number" step="0.001" value="${z.toFixed ? z.toFixed(3) : z}"/></div>
      <div><label>Heading</label><input class="c-h" type="number" step="0.1" value="${h.toFixed ? h.toFixed(1) : h}"/></div>
    </div>
  `;
}

function addCoordBlock(where, coords) {
  const wrap = document.createElement('div');
  wrap.className = 'block';
  wrap.innerHTML = coordBlockHtml(coords);
  wrap.appendChild(makeRemoveButton(() => wrap.remove()));
  qs('#' + where).appendChild(wrap);
}

/* =============== ACTIONS =============== */

function addActionBlock(coords) {
  const wrap = document.createElement('div');
  wrap.className = 'block';
  wrap.innerHTML = `
    <div class="row3">
      <div>
        <label>Typ akce</label>
        <select class="a-type">
          <option value="harvest">harvest</option>
          <option value="process">process</option>
          <option value="sell">sell</option>
        </select>
      </div>
      <div><label>X</label><input class="a-x" type="number" step="0.001" value="${(coords.x ?? 0).toFixed(3)}"/></div>
      <div><label>Y</label><input class="a-y" type="number" step="0.001" value="${(coords.y ?? 0).toFixed(3)}"/></div>
    </div>
    <div class="row3">
      <div><label>Z</label><input class="a-z" type="number" step="0.001" value="${(coords.z ?? 0).toFixed(3)}"/></div>
      <div class="settings harvest">
        <label>Item</label><input class="s-item" placeholder="grape" value="grape"/>
      </div>
      <div class="settings harvest">
        <label>Count min/max</label>
        <div class="kv">
          <input class="s-cmin" type="number" value="1"/>
          <input class="s-cmax" type="number" value="3"/>
        </div>
      </div>
    </div>
    <div class="row">
      <div class="settings harvest"><label>Cooldown (ms)</label><input class="s-cd" type="number" value="3000"/></div>
      <div class="settings process"><label>From → To</label><div class="kv"><input class="s-from" placeholder="grape" value="grape"/><input class="s-to" placeholder="grape_juice" value="grape_juice"/></div></div>
      <div class="settings process"><label>Počet (z → do)</label><div class="kv"><input class="s-fromCnt" type="number" value="2"/><input class="s-toCnt" type="number" value="1"/></div></div>
      <div class="settings sell"><label>Item</label><input class="s-sellItem" placeholder="grape_juice" value="grape_juice"/></div>
      <div class="settings sell"><label>Cena</label><input class="s-price" type="number" value="50"/></div>
    </div>
  `;

  const remove = makeRemoveButton(() => wrap.remove());
  wrap.appendChild(remove);

  const typeSelect = qs('.a-type', wrap);
  const updateVis = () => {
    qsa('.settings', wrap).forEach(s => s.style.display = 'none');
    qsa('.settings.' + typeSelect.value, wrap).forEach(s => s.style.display = 'block');
  };
  typeSelect.addEventListener('change', updateVis);
  updateVis();

  qs('#actions').appendChild(wrap);
}

/* =============== NPC =============== */

function addNpcBlock(coords) {
  const wrap = document.createElement('div');
  wrap.className = 'block npc-block';

  // build HTML
  wrap.innerHTML = `
    <div style="display:flex; align-items:center; justify-content:space-between;">
      <h3 style="margin:0;font-size:14px;color:#bfc7e6;">NPC</h3>
    </div>

    <label>Model</label>
    <input class="npc-model" placeholder="s_m_m_dockwork_01" list="npc-presets"/>

    <div class="row4">
      <div><label>X</label><input class="npc-x" type="number" step="0.001"/></div>
      <div><label>Y</label><input class="npc-y" type="number" step="0.001"/></div>
      <div><label>Z</label><input class="npc-z" type="number" step="0.001"/></div>
      <div><label>Heading</label><input class="npc-h" type="number" step="0.1"/></div>
    </div>

    <div class="interaction" style="margin-top:8px;">
      <label>Typ interakce</label>
      <select class="npc-int-type">
        <option value="open_storage">Otevřít sklad</option>
        <option value="spawn_vehicle">Spawn vozidla</option>
        <option value="start_action">Spustit akci</option>
      </select>

      <div class="npc-int-target" style="margin-top:6px;"></div>
    </div>
  `;

  // set coords
  qs('.npc-x', wrap).value = (coords.x ?? 0).toFixed(3);
  qs('.npc-y', wrap).value = (coords.y ?? 0).toFixed(3);
  qs('.npc-z', wrap).value = (coords.z ?? 0).toFixed(3);
  qs('.npc-h', wrap).value = (coords.h ?? 0).toFixed(1);

  // controls
  const remove = makeRemoveButton(() => wrap.remove());
  wrap.appendChild(remove);

  const typeSelect = qs('.npc-int-type', wrap);
  const targetDiv = qs('.npc-int-target', wrap);

  const updateTarget = () => {
    const type = typeSelect.value;
    if (type === 'open_storage') {
      targetDiv.innerHTML = `
        <label>Cíl</label>
        <select class="npc-target">
          ${optionsHtml(jobResources.storages)}
        </select>
      `;
    } else if (type === 'spawn_vehicle') {
      targetDiv.innerHTML = `
        <label>Garáž</label>
        <select class="npc-garage">${optionsHtml(jobResources.garages)}</select>
        <label>Model</label>
        <select class="npc-vehmodel">${(jobResources.vehicles || []).map(m => `<option value="${m}">${m}</option>`).join('')}</select>
      `;
    } else if (type === 'start_action') {
      targetDiv.innerHTML = `
        <label>Cíl</label>
        <select class="npc-target">
          ${optionsHtml(jobResources.actions)}
        </select>
      `;
    }
  };

  typeSelect.addEventListener('change', updateTarget);
  updateTarget();

  qs('#npcs').appendChild(wrap);
}

function refreshNpcTargetsInAllBlocks() {
  qsa('.npc-block').forEach(block => {
    const typeSelect = qs('.npc-int-type', block);
    if (!typeSelect) return;
    const type = typeSelect.value;
    const targetDiv = qs('.npc-int-target', block);
    if (!targetDiv) return;

    if (type === 'open_storage' || type === 'start_action') {
      const list = type === 'open_storage' ? jobResources.storages : jobResources.actions;
      targetDiv.innerHTML = `
        <label>Cíl</label>
        <select class="npc-target">
          ${optionsHtml(list)}
        </select>
      `;
    } else if (type === 'spawn_vehicle') {
      targetDiv.innerHTML = `
        <label>Garáž</label>
        <select class="npc-garage">${optionsHtml(jobResources.garages)}</select>
        <label>Model</label>
        <select class="npc-vehmodel">${(jobResources.vehicles || []).map(m => `<option value="${m}">${m}</option>`).join('')}</select>
      `;
    }
  });
}

/* =============== LOAD RESOURCES FOR NPC (FROM SERVER) =============== */

function currentJobName() {
  return (qs('#jobName').value || '').trim();
}

function loadResourcesForCurrentJob() {
  const jobName = currentJobName();
  if (!jobName) {
    alert('Nejprve vyplň název jobu (internal).');
    return;
  }
  // požádáme klient → server o seznam cílů pro daný job
  fetchNUI('getJobResources', { jobName }).then(res => {
    jobResources = {
      storages: res.storages || [],
      garages: res.garages || [],
      actions: res.actions || [],
      vehicles: res.vehicles || []
    };
    refreshNpcTargetsInAllBlocks();
  });
}

/* =============== SAVE PAYLOAD =============== */

function onSave() {
  const payload = collectPayload();
  payload.token = TOKEN;
  fetchNUI('saveAll', payload);
}

function collectPayload() {
  const name = (qs('#jobName').value || '').trim();
  const label = (qs('#jobLabel').value || '').trim();

  // grades
  const grades = qsa('#grades .block').map(w => {
    const grade = numberOr(qs('.g-grade', w).value, 0);
    const gLabel = (qs('.g-label', w).value || '').trim();
    const salary = numberOr(qs('.g-salary', w).value, 0);
    return { grade, label: gLabel, salary };
  }).filter(g => g.label !== '');

  // coords helper
  const readCoord = (wrap) => ({
    x: numberOr(qs('.c-x', wrap).value, 0),
    y: numberOr(qs('.c-y', wrap).value, 0),
    z: numberOr(qs('.c-z', wrap).value, 0),
    h: numberOr(qs('.c-h', wrap).value, 0)
  });

  // garages
  const garages = qsa('#garages .block').map(w => ({ coords: readCoord(w), settings: {} }));

  // storages
  const storages = qsa('#storages .block').map(w => ({ coords: readCoord(w), capacity: 200 }));

  // personal storages
  const personalStorages = qsa('#pstorages .block').map(w => ({ coords: readCoord(w) }));

  // actions
  const actions = qsa('#actions .block').map(w => {
    const type = qs('.a-type', w).value;
    const ax = numberOr(qs('.a-x', w).value, 0);
    const ay = numberOr(qs('.a-y', w).value, 0);
    const az = numberOr(qs('.a-z', w).value, 0);
    const base = { action_type: type, coords: { x: ax, y: ay, z: az } };
    if (type === 'harvest') {
      base.settings = {
        item: (qs('.s-item', w).value || 'grape').trim(),
        countMin: numberOr(qs('.s-cmin', w).value, 1),
        countMax: numberOr(qs('.s-cmax', w).value, 3),
        cooldown: numberOr(qs('.s-cd', w).value, 3000)
      };
    } else if (type === 'process') {
      base.settings = {
        from: (qs('.s-from', w).value || 'grape').trim(),
        to: (qs('.s-to', w).value || 'grape_juice').trim(),
        fromCount: numberOr(qs('.s-fromCnt', w).value, 2),
        toCount: numberOr(qs('.s-toCnt', w).value, 1)
      };
    } else if (type === 'sell') {
      base.settings = {
        item: (qs('.s-sellItem', w).value || 'grape_juice').trim(),
        price: numberOr(qs('.s-price', w).value, 50)
      };
    }
    return base;
  });

  // NPC
  const npcs = qsa('#npcs .npc-block').map(w => {
    const model = (qs('.npc-model', w).value || '').trim();
    const coords = {
      x: numberOr(qs('.npc-x', w).value, 0),
      y: numberOr(qs('.npc-y', w).value, 0),
      z: numberOr(qs('.npc-z', w).value, 0),
      h: numberOr(qs('.npc-h', w).value, 0)
    };
    const type = qs('.npc-int-type', w).value;
    let inter = null;
    if (type === 'open_storage') {
      const sel = qs('.npc-target', w);
      if (sel) inter = { type, id: numberOr(sel.value, 0) };
    } else if (type === 'spawn_vehicle') {
      const gSel = qs('.npc-garage', w);
      const mSel = qs('.npc-vehmodel', w);
      if (gSel && mSel) inter = { type, garageId: numberOr(gSel.value, 0), model: (mSel.value || '').trim() };
    } else if (type === 'start_action') {
      const sel = qs('.npc-target', w);
      if (sel) inter = { type, actionId: numberOr(sel.value, 0) };
    }
    return { model, coords, interactions: inter ? [inter] : [] };
  }).filter(n => n.model !== '');

  return {
    name, label,
    grades,
    garages,
    storages,
    personalStorages,
    actions,
    npcs
  };
}