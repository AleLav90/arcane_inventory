const resourceName = window.GetParentResourceName ? window.GetParentResourceName() : 'arcane_inventory';

const EQUIP_SLOT_META = {
    head:  { label: 'Testa',   icon: '🪖' },
    face:  { label: 'Viso',    icon: '🤿' },
    body:  { label: 'Corpo',   icon: '🧥' },
    hands: { label: 'Mani',    icon: '🧤' },
    back:  { label: 'Spalle',  icon: '🎒' },
    legs:  { label: 'Gambe',   icon: '👖' },
    feet:  { label: 'Piedi',   icon: '🥾' },
    map:   { label: 'Mappa',   icon: '🗺️' },
    radio: { label: 'Radio',   icon: '📻' },
    keys:  { label: 'Chiavi',  icon: '🔑' },
    ammo:  { label: 'Giberna', icon: '🧨' }
};

let state = {
    player: null,
    secondary: null,
    internalStashes: {},
    internalStashOrder: [],
    minimizedStashes: {},
    sessionWinCoords: {},
    pendingSyncRender: false,
    internalShiftToExternal: true,
    skillsDef: {},
    hudVisible: false,
    activeHotbarFlashSlot: null,
    pinnedInspector: null,
    searchQuery: '',
    activeCategory: 'all'
};

function canContainerLockSlots(containerId) {
    if (!containerId) return false;
    if (containerId === 'player' || containerId === 'equipment') return true;
    return String(containerId).startsWith('stash_');
}

function isItemSlotLocked(item) {
    return !!(item && item.metadata && item.metadata.locked === true);
}

function isAnyInventoryFilterActive() {
    return (state.activeCategory && state.activeCategory !== 'all') || (state.searchQuery && state.searchQuery.trim() !== '');
}

function doesItemMatchFilter(item) {
    if (!isAnyInventoryFilterActive()) return null;
    if (!item || item.isVirtualKeyring) return false;

    const cat = state.activeCategory || 'all';
    if (cat !== 'all') {
        const iCat = String(item.category || 'misc').toLowerCase();
        if (cat === 'locked') {
            if (!isItemSlotLocked(item)) return false;
        } else if (cat === 'weapon') {
            if (!item.weapon && iCat !== 'weapon' && iCat !== 'attachment') return false;
        } else if (cat === 'ammo') {
            if (iCat !== 'ammo') return false;
        } else if (cat === 'medical') {
            if (iCat !== 'medical') return false;
        } else if (cat === 'food_drink') {
            if (iCat !== 'food' && iCat !== 'drink') return false;
        } else if (cat === 'clothing') {
            if (iCat !== 'clothing') return false;
        } else if (cat === 'gear') {
            if (iCat !== 'gear') return false;
        } else if (cat === 'material') {
            if (iCat !== 'material' && iCat !== 'misc') return false;
        }
    }

    const q = (state.searchQuery || '').trim().toLowerCase();
    if (q !== '') {
        const hay = [
            InventoryLanguage.text(item.label || ''),
            InventoryLanguage.text(item.description || ''),
            item.label || '',
            item.name || '',
            item.description || '',
            (item.metadata && item.metadata.plate) || '',
            (item.metadata && item.metadata.serial) || ''
        ].join(' ').toLowerCase();
        if (!hay.includes(q)) return false;
    }

    return true;
}

function syncQoLToolbarControls() {
    const inp = document.getElementById('inv-search-input');
    if (inp && inp.value !== state.searchQuery) {
        inp.value = state.searchQuery;
    }
    const clearBtn = document.getElementById('btn-clear-search');
    if (clearBtn) {
        clearBtn.classList.toggle('hidden', !state.searchQuery || state.searchQuery.trim() === '');
    }
    document.querySelectorAll('#inv-category-pills .qol-cat-pill').forEach((btn) => {
        btn.classList.toggle('active', btn.dataset.cat === (state.activeCategory || 'all'));
    });
}

function applyLiveFilterClassesToDOM() {
    syncQoLToolbarControls();
    const filterActive = isAnyInventoryFilterActive();
    document.querySelectorAll('#tab-inventory .inv-slot, #floating-stashes-layer .inv-slot').forEach((slotEl) => {
        const cId = slotEl.dataset.container;
        if (cId === 'equipment') {
            slotEl.classList.remove('slot-filter-dimmed', 'slot-filter-match');
            return;
        }
        if (!filterActive) {
            slotEl.classList.remove('slot-filter-dimmed', 'slot-filter-match');
            return;
        }
        const slotKey = slotEl.dataset.slot;
        const item = findCurrentItemInState(cId, slotKey);
        const matched = doesItemMatchFilter(item);
        slotEl.classList.toggle('slot-filter-match', matched === true);
        slotEl.classList.toggle('slot-filter-dimmed', matched !== true);
    });
}

async function toggleSlotFavoriteLock(containerId, slotId, item) {
    if (!item || item.isVirtualKeyring || !canContainerLockSlots(containerId)) return;
    const payloadSlot = containerId === 'equipment' ? String(slotId) : Number(slotId);
    const res = await postNUI('toggleItemLock', {
        containerId,
        slot: payloadSlot,
        activeSecondaryId: state.secondary ? state.secondary.id : null,
        activeInternalId: getPrimaryInternalStash()?.id || null,
        activeInternalIds: getOpenInternalStashIds()
    });
    applyMoveResult(res);
}

async function triggerSortContainer(containerId) {
    if (!containerId) return;
    const res = await postNUI('sortContainer', {
        containerId,
        activeSecondaryId: state.secondary ? state.secondary.id : null,
        activeInternalId: getPrimaryInternalStash()?.id || null,
        activeInternalIds: getOpenInternalStashIds()
    });
    applyMoveResult(res);
}

const FLOAT_WIN_WIDTH = 348;
const FLOAT_POS_STORAGE_KEY = 'arcane_inv_float_pos_v2';
const UI_LAYOUT_STORAGE_KEY = 'arcane_inv_ui_layout_v1';
const ALLOWED_HUD_THEMES = {
    default: 'Classico Arcane',
    tactical: 'Tactical Extraction',
    glass: 'Obsidian Glass RP',
    wasteland: 'Wasteland Survivor',
    crystal: 'Arcane Crystal',
    journal: 'Arcane Field Journal',
    tacticalpro: 'Arcane Tactical Pro'
};
let serverDefaultHudTheme = 'default';

function normalizeHudTheme(val) {
    return (typeof val === 'string' && Object.prototype.hasOwnProperty.call(ALLOWED_HUD_THEMES, val)) ? val : null;
}

function toPlainObject(val) {
    if (!val || typeof val !== 'object' || Array.isArray(val)) return {};
    return { ...val };
}

let floatWinPositions = {};
let uiLayout = {
    version: 1,
    rev: 0,
    updatedAt: 0,
    locked: false,
    theme: null,
    panels: {},
    floatWins: {}
};

let mainPanelOrder = ['secondary', 'backpack', 'equipment', 'skills', 'topbar'];
let mainPanelDrag = {
    active: false,
    moved: false,
    panelId: null,
    panelEl: null,
    startX: 0,
    startY: 0,
    startDx: 0,
    startDy: 0,
    natLeft: 0,
    natTop: 0,
    width: 0,
    height: 0
};

function hydrateFloatPositionsFromLayout() {
    if (!uiLayout || typeof uiLayout.floatWins !== 'object' || !uiLayout.floatWins) return;
    const vw = Math.max(1, window.innerWidth || 1920);
    const vh = Math.max(1, window.innerHeight || 1080);
    Object.keys(uiLayout.floatWins).forEach((k) => {
        const entry = uiLayout.floatWins[k];
        if (!entry || typeof entry !== 'object') return;
        if (typeof entry.xPct === 'number' && typeof entry.yPct === 'number') {
            floatWinPositions[k] = {
                x: Math.round(entry.xPct * vw),
                y: Math.round(entry.yPct * vh)
            };
        } else if (typeof entry.x === 'number' && typeof entry.y === 'number') {
            floatWinPositions[k] = { x: Math.round(entry.x), y: Math.round(entry.y) };
        }
    });
}

try {
    const rawPos = window.localStorage && window.localStorage.getItem(FLOAT_POS_STORAGE_KEY);
    if (rawPos) floatWinPositions = toPlainObject(JSON.parse(rawPos));
} catch (_) {
    floatWinPositions = {};
}

try {
    const rawLayout = window.localStorage && window.localStorage.getItem(UI_LAYOUT_STORAGE_KEY);
    if (rawLayout) {
        const parsed = JSON.parse(rawLayout);
        if (parsed && typeof parsed === 'object' && !Array.isArray(parsed)) {
            uiLayout = {
                version: 1,
                rev: Number(parsed.rev) || 0,
                updatedAt: Number(parsed.updatedAt) || 0,
                locked: !!parsed.locked,
                theme: normalizeHudTheme(parsed.theme),
                panels: toPlainObject(parsed.panels),
                floatWins: toPlainObject(parsed.floatWins)
            };
            floatWinPositions = {};
            hydrateFloatPositionsFromLayout();
        }
    }
} catch (_) {}

const customWorkspaces = new Set(['crystal', 'journal', 'tacticalpro']);
function panelStorageKey(id) {
    const theme = getResolvedHudTheme();
    return customWorkspaces.has(theme) ? theme + ':' + id : id;
}

function hasAnyCustomLayoutOffset() {
    const pKeys = Object.keys(uiLayout.panels || {}).filter(k => panelStorageKey(k.split(':').pop()) === k);
    const hasPanel = pKeys.some((k) => {
        const p = uiLayout.panels[k];
        return p && (Math.abs(Number(p.dxPct) || 0) > 0.0005 || Math.abs(Number(p.dyPct) || 0) > 0.0005);
    });
    if (hasPanel) return true;
    return Object.keys(uiLayout.floatWins || {}).length > 0 || Object.keys(floatWinPositions || {}).length > 0;
}

function getResolvedHudTheme() {
    return normalizeHudTheme(uiLayout.theme) || normalizeHudTheme(serverDefaultHudTheme) || 'default';
}

function closeHudThemePopover() {
    const pop = document.getElementById('hud-theme-popover');
    if (pop) pop.classList.add('hidden');
    document.getElementById('btn-hud-theme')?.classList.remove('is-open');
}

function applyActiveHudThemeToDOM() {
    const activeTheme = getResolvedHudTheme();
    document.body.dataset.hudTheme = activeTheme;
    document.body.classList.toggle('custom-workspace', customWorkspaces.has(activeTheme));

    const themeBtn = document.getElementById('btn-hud-theme');
    if (themeBtn) {
        const label = ALLOWED_HUD_THEMES[activeTheme] || 'Classico Arcane';
        themeBtn.title = `Stile HUD attivo: ${label} • Clicca per cambiare tema`;
        themeBtn.dataset.activeTheme = activeTheme;
    }

    document.querySelectorAll('#hud-theme-popover .theme-opt-btn').forEach((btn) => {
        btn.classList.toggle('active', btn.dataset.hudTheme === activeTheme);
    });
}

applyActiveHudThemeToDOM();

function updateLayoutControlButtonsUI() {
    applyActiveHudThemeToDOM();
    const modal = document.getElementById('inventory-modal');
    const lockBtn = document.getElementById('btn-layout-lock');
    const resetBtn = document.getElementById('btn-layout-reset');
    const isLocked = !!uiLayout.locked;

    if (modal) {
        modal.classList.toggle('layout-is-locked', isLocked);
    }
    if (lockBtn) {
        lockBtn.textContent = isLocked ? '🔒' : '🔓';
        lockBtn.classList.toggle('is-locked', isLocked);
        lockBtn.title = isLocked
            ? 'Layout bloccato (nessuno spostamento accidentale) • Clicca per sbloccare i riquadri'
            : 'Riquadri trascinabili dalle testate • Clicca per bloccare il layout';
    }
    if (resetBtn) {
        const hasCustom = hasAnyCustomLayoutOffset();
        resetBtn.classList.toggle('has-custom', hasCustom);
    }
}

function persistUILayout(immediate = false) {
    uiLayout.version = 1;
    uiLayout.rev = (Number(uiLayout.rev) || 0) + 1;
    uiLayout.updatedAt = Date.now();
    uiLayout.panels = toPlainObject(uiLayout.panels);
    uiLayout.floatWins = toPlainObject(uiLayout.floatWins);
    try {
        if (window.localStorage) {
            window.localStorage.setItem(UI_LAYOUT_STORAGE_KEY, JSON.stringify(uiLayout));
            window.localStorage.setItem(FLOAT_POS_STORAGE_KEY, JSON.stringify(floatWinPositions));
        }
    } catch (_) {}
    updateLayoutControlButtonsUI();
    postNUI('saveUILayout', { layout: uiLayout, immediate: !!immediate }).catch(() => {});
}

function saveFloatWinPositions() {
    const vw = Math.max(1, window.innerWidth || 1920);
    const vh = Math.max(1, window.innerHeight || 1080);
    const cleanFloats = {};
    Object.keys(toPlainObject(floatWinPositions)).forEach((k) => {
        const pt = floatWinPositions[k];
        if (pt && typeof pt.x === 'number' && typeof pt.y === 'number') {
            cleanFloats[k] = {
                x: Math.round(pt.x),
                y: Math.round(pt.y),
                xPct: Number((pt.x / vw).toFixed(5)),
                yPct: Number((pt.y / vh).toFixed(5))
            };
        }
    });
    uiLayout.floatWins = cleanFloats;
    persistUILayout(false);
}

function ingestIncomingUILayout(incoming) {
    if (!incoming || typeof incoming !== 'object' || Array.isArray(incoming)) {
        updateLayoutControlButtonsUI();
        return;
    }
    const incTs = Number(incoming.updatedAt) || 0;
    const locTs = Number(uiLayout.updatedAt) || 0;
    const incRev = Number(incoming.rev) || 0;
    const locRev = Number(uiLayout.rev) || 0;
    if (locTs === 0 || incTs > locTs || (incTs === locTs && incRev >= locRev)) {
        uiLayout = {
            version: 1,
            rev: Math.max(incRev, locRev),
            updatedAt: incTs || Date.now(),
            locked: !!incoming.locked,
            theme: normalizeHudTheme(incoming.theme) || normalizeHudTheme(uiLayout.theme),
            panels: toPlainObject(incoming.panels),
            floatWins: toPlainObject(incoming.floatWins)
        };
        floatWinPositions = {};
        hydrateFloatPositionsFromLayout();
        try {
            if (window.localStorage) {
                window.localStorage.setItem(UI_LAYOUT_STORAGE_KEY, JSON.stringify(uiLayout));
                window.localStorage.setItem(FLOAT_POS_STORAGE_KEY, JSON.stringify(floatWinPositions));
            }
        } catch (_) {}
    }
    updateLayoutControlButtonsUI();
}

function focusMainPanelDOMOnly(panelId) {
    if (!panelId) return;
    mainPanelOrder = mainPanelOrder.filter((id) => id !== panelId);
    mainPanelOrder.push(panelId);
    mainPanelOrder.forEach((id, idx) => {
        const el = document.querySelector(`[data-layout-panel="${id}"]`);
        if (el) {
            el.style.zIndex = String(12 + idx);
        }
    });
}

function clampPanelOffset(natLeft, natTop, width, height, wantDx, wantDy, enableSnap = false) {
    const vw = window.innerWidth || 1920;
    const vh = window.innerHeight || 1080;
    const margin = 6;
    const minLeft = margin;
    const maxLeft = Math.max(margin, vw - width - margin);
    const minTop = margin;
    const maxTop = Math.max(margin, vh - Math.min(height, vh - margin * 2) - margin);

    const visLeft = Math.min(maxLeft, Math.max(minLeft, natLeft + wantDx));
    const visTop = Math.min(maxTop, Math.max(minTop, natTop + wantDy));

    let dx = Math.round(visLeft - natLeft);
    let dy = Math.round(visTop - natTop);
    if (enableSnap) {
        if (Math.abs(dx) <= 7) dx = 0;
        if (Math.abs(dy) <= 7) dy = 0;
    }
    return { dx, dy };
}

function applySinglePanelPosition(panelEl) {
    if (!panelEl) return;
    const panelId = panelEl.dataset.layoutPanel;
    if (!panelId || panelEl.classList.contains('hidden')) return;

    const curDx = Number(panelEl.__appliedDx) || 0;
    const curDy = Number(panelEl.__appliedDy) || 0;
    const rect = panelEl.getBoundingClientRect();
    if (!rect || rect.width <= 0 || rect.height <= 0) return;

    const saved = uiLayout.panels && uiLayout.panels[panelStorageKey(panelId)];
    if (!saved || (Math.abs(Number(saved.dxPct) || 0) < 0.0005 && Math.abs(Number(saved.dyPct) || 0) < 0.0005)) {
        panelEl.__appliedDx = 0;
        panelEl.__appliedDy = 0;
        panelEl.style.transform = '';
        return;
    }

    const natLeft = rect.left - curDx;
    const natTop = rect.top - curDy;
    const wantDx = (Number(saved.dxPct) || 0) * (window.innerWidth || 1920);
    const wantDy = (Number(saved.dyPct) || 0) * (window.innerHeight || 1080);
    const { dx, dy } = clampPanelOffset(natLeft, natTop, rect.width, rect.height, wantDx, wantDy, false);

    panelEl.__appliedDx = dx;
    panelEl.__appliedDy = dy;
    panelEl.style.transform = (dx === 0 && dy === 0) ? '' : `translate3d(${dx}px, ${dy}px, 0)`;
}

function applyAllMainPanelPositions() {
    updateLayoutControlButtonsUI();
    document.querySelectorAll('[data-layout-panel]').forEach((el) => {
        applySinglePanelPosition(el);
    });
    mainPanelOrder.forEach((id, idx) => {
        const el = document.querySelector(`[data-layout-panel="${id}"]`);
        if (el) el.style.zIndex = String(12 + idx);
    });
}

function resetAllUILayoutPositions() {
    for (const key of Object.keys(uiLayout.panels || {})) {
        if (panelStorageKey(key.split(':').pop()) === key) delete uiLayout.panels[key];
    }
    uiLayout.floatWins = {};
    floatWinPositions = {};
    state.sessionWinCoords = {};
    document.querySelectorAll('[data-layout-panel]').forEach((el) => {
        el.__appliedDx = 0;
        el.__appliedDy = 0;
        el.style.transform = '';
    });
    mainPanelOrder = ['secondary', 'backpack', 'equipment', 'skills', 'topbar'];
    applyAllMainPanelPositions();

    persistUILayout(true);

    if (!document.getElementById('inventory-modal')?.classList.contains('hidden')) {
        const layer = document.getElementById('floating-stashes-layer');
        if (layer) {
            layer.querySelectorAll('.floating-stash-win').forEach((winEl) => {
                const sid = winEl.dataset.stashId;
                const intSt = sid && state.internalStashes[sid];
                if (intSt) {
                    const cleanPos = getLockedFloatingPosition(intSt);
                    winEl.style.left = `${cleanPos.x}px`;
                    winEl.style.top = `${cleanPos.y}px`;
                }
            });
        }
        renderFloatingStashes(state.secondary && state.secondary.id);
        requestAnimationFrame(syncStageViewportToLua);
    }
}

let floatingWinDrag = {
    active: false,
    stashId: null,
    posKey: null,
    winEl: null,
    offsetX: 0,
    offsetY: 0
};

let drag = {
    pending: false,
    active: false,
    ctrlSplit: false,
    startX: 0,
    startY: 0,
    sourceContainer: null,
    sourceSlot: null,
    item: null,
    originEl: null,
    hoveredSlotEl: null
};

let splitModalCtx = null;

let studioState = {
    open: false,
    containerId: null,
    slotId: null,
    item: null,
    dragging: false,
    lastX: 0,
    lastY: 0
};

let previewRotate = {
    dragging: false,
    lastX: 0
};

async function postNUI(endpoint, payload = {}) {
    const resp = await fetch(`https://${resourceName}/${endpoint}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify(payload)
    });
    return resp.json();
}

function formatKg(grams) {
    return ((grams || 0) / 1000).toFixed(1);
}

function durabilityColor(pct) {
    if (pct > 55) return '#10b981';
    if (pct > 25) return '#f59e0b';
    return '#ef4444';
}

const itemImageCache = new Map();

function getItemImageCandidates(item) {
    if (!item || !item.name) return [];
    const list = [];
    if (item.image) {
        const custom = /\.[a-zA-Z0-9]+$/.test(item.image) ? item.image : `${item.image}.png`;
        list.push(`assets/items/${custom}`);
    }
    list.push(`assets/items/${item.name}.png`);
    const lower = String(item.name).toLowerCase();
    if (lower !== item.name) {
        list.push(`assets/items/${lower}.png`);
    }
    return list;
}

function getItemCacheKey(item) {
    return item ? `${item.name || ''}::${item.image || ''}` : '';
}

function applyResolvedIconToNode(node, url) {
    node.innerHTML = '';
    const img = document.createElement('img');
    img.src = url;
    img.alt = '';
    img.draggable = false;
    img.className = 'slot-icon-img';
    node.appendChild(img);
}

function probeItemImage(item, cacheKey) {
    const candidates = getItemImageCandidates(item);
    let idx = 0;

    const tryNext = () => {
        if (idx >= candidates.length) {
            itemImageCache.set(cacheKey, false);
            return;
        }
        const candidateUrl = candidates[idx++];
        const probe = new Image();
        probe.onload = () => {
            itemImageCache.set(cacheKey, candidateUrl);
            document.querySelectorAll(`[data-item-img-key="${CSS.escape(cacheKey)}"]`).forEach((el) => {
                applyResolvedIconToNode(el, candidateUrl);
            });
        };
        probe.onerror = tryNext;
        probe.src = candidateUrl;
    };

    tryNext();
}

function createItemIconElement(item, className = 'slot-icon') {
    const el = document.createElement('div');
    el.className = className;
    if (!item) return el;
    el.classList.add('slot-occupied');
    el.dataset.itemCat = String(item.category || (item.weapon ? 'weapon' : 'misc'));

    const cacheKey = getItemCacheKey(item);
    el.dataset.itemImgKey = cacheKey;

    const cached = itemImageCache.get(cacheKey);
    if (typeof cached === 'string') {
        applyResolvedIconToNode(el, cached);
    } else {
        el.textContent = item.icon || '📦';
        if (cached === undefined) {
            itemImageCache.set(cacheKey, 'pending');
            probeItemImage(item, cacheKey);
        }
    }
    return el;
}

function hasRealExternalContainer() {
    const sec = state.secondary;
    if (!sec || !sec.id) return false;
    const id = String(sec.id).toLowerCase();
    if (id.startsWith('stash_') || id.startsWith('loot_') || id.startsWith('psearch_')) return true;
    const lowLabel = String(sec.label || '').toLowerCase();
    if (!lowLabel.includes('trascina qui')) return true;
    const items = sec.items || {};
    return Object.keys(items).some((k) => !!items[k]);
}

function getOpenInternalStashIds() {
    return state.internalStashOrder.filter((id) => !!state.internalStashes[id]);
}

function getPrimaryInternalStash() {
    const ids = getOpenInternalStashIds();
    return ids.length > 0 ? state.internalStashes[ids[ids.length - 1]] : null;
}

function findOpenStashByKind(kind) {
    const ids = getOpenInternalStashIds();
    for (let i = ids.length - 1; i >= 0; i--) {
        const st = state.internalStashes[ids[i]];
        if (st && st.kind === kind) return st;
    }
    return null;
}

function upsertOpenInternalStash(stashPayload) {
    if (!stashPayload || !stashPayload.id) return;
    const id = stashPayload.id;
    if (!stashPayload.kind) {
        stashPayload.kind = String(id).startsWith('stash_keys_')
            ? 'keys'
            : (String(id).startsWith('stash_ammo_') ? 'ammo' : 'bag');
    }
    state.internalStashes[id] = stashPayload;
    state.internalStashOrder = state.internalStashOrder.filter((x) => x !== id);
    state.internalStashOrder.push(id);
}

function closeInternalStashById(stashId) {
    if (!stashId) return;
    delete state.internalStashes[stashId];
    delete state.minimizedStashes[stashId];
    delete state.sessionWinCoords[stashId];
    state.internalStashOrder = state.internalStashOrder.filter((x) => x !== stashId);
}

function clearAllOpenInternalStashes() {
    state.internalStashes = {};
    state.internalStashOrder = [];
    state.minimizedStashes = {};
    state.sessionWinCoords = {};
    floatingWinDrag.active = false;
    floatingWinDrag.winEl = null;
}

function focusFloatingStashDOMOnly(stashId) {
    if (!stashId || !state.internalStashes[stashId]) return;
    state.internalStashOrder = state.internalStashOrder.filter((x) => x !== stashId);
    state.internalStashOrder.push(stashId);
    const ids = getOpenInternalStashIds();
    const topId = ids[ids.length - 1];
    ids.forEach((id, idx) => {
        const el = document.querySelector(`.floating-stash-win[data-stash-id="${CSS.escape(id)}"]`);
        if (el) {
            el.style.zIndex = String(265 + idx);
            el.classList.toggle('is-focused', id === topId);
        }
    });
}

function clampFloatingCoords(x, y, winW = FLOAT_WIN_WIDTH, winH = 54) {
    const maxX = Math.max(10, window.innerWidth - winW - 10);
    const maxY = Math.max(10, window.innerHeight - winH - 10);
    return {
        x: Math.round(Math.min(maxX, Math.max(10, x))),
        y: Math.round(Math.min(maxY, Math.max(10, y)))
    };
}

function resolveFloatingPosKey(st) {
    if (!st || !st.id) return 'bag';
    const id = String(st.id);
    if (st.kind === 'keys' || id.startsWith('stash_keys_')) return 'keys';
    return `stash::${id}`;
}

function resolveDefaultKindFallbackKey(st) {
    if (!st) return 'kind::bag';
    const id = String(st.id || '');
    if (st.kind === 'keys' || id.startsWith('stash_keys_')) return 'kind::keys';
    if (st.kind === 'ammo' || id.startsWith('stash_ammo_')) return 'kind::ammo';
    return 'kind::bag';
}

function computeCleanRightStackPosition(st) {
    const id = String((st && st.id) || '');
    const isKeys = st && (st.kind === 'keys' || id.startsWith('stash_keys_'));
    const isAmmo = st && (st.kind === 'ammo' || id.startsWith('stash_ammo_'));

    const eqEl = document.getElementById('inv-panel-equipment');
    const eqRect = eqEl ? eqEl.getBoundingClientRect() : null;
    const shellEl = document.querySelector('.inv-shell');
    const shellRect = shellEl ? shellEl.getBoundingClientRect() : null;
    const refRect = (eqRect && eqRect.width > 0) ? eqRect : shellRect;
    const baseRightX = (refRect && refRect.width > 0)
        ? (refRect.right - FLOAT_WIN_WIDTH - 10)
        : (window.innerWidth - FLOAT_WIN_WIDTH - 36);
    const baseTopY = (eqRect && eqRect.height > 0)
        ? (eqRect.top + 10)
        : ((shellRect && shellRect.height > 0) ? (shellRect.top + 78) : Math.round(window.innerHeight * 0.14));

    let targetY = baseTopY;
    if (isAmmo) {
        targetY = baseTopY + 244;
    } else if (isKeys) {
        targetY = baseTopY + 422;
    }
    return clampFloatingCoords(baseRightX, targetY);
}

function avoidCollisionWithOpenWindows(stashId, candidate) {
    let pt = clampFloatingCoords(candidate.x, candidate.y);
    const otherCoords = Object.keys(state.sessionWinCoords)
        .filter((oid) => oid !== stashId && !!state.internalStashes[oid])
        .map((oid) => state.sessionWinCoords[oid]);

    for (let attempt = 0; attempt < 8; attempt++) {
        const collides = otherCoords.some((oc) => (
            oc && Math.abs(oc.x - pt.x) < 70 && Math.abs(oc.y - pt.y) < 52
        ));
        if (!collides) break;
        const nextY = pt.y + 182;
        if (nextY <= window.innerHeight - 170) {
            pt = clampFloatingCoords(pt.x, nextY);
        } else {
            pt = clampFloatingCoords(pt.x - (FLOAT_WIN_WIDTH + 12), Math.max(80, pt.y - 182));
        }
    }
    return pt;
}

function getLockedFloatingPosition(st) {
    const stashId = st.id;
    if (state.sessionWinCoords[stashId]) {
        return state.sessionWinCoords[stashId];
    }

    const posKey = resolveFloatingPosKey(st);
    const kindKey = resolveDefaultKindFallbackKey(st);
    const savedSpecific = floatWinPositions[posKey];
    const savedKind = floatWinPositions[kindKey];

    let initial;
    if (savedSpecific && typeof savedSpecific.x === 'number' && typeof savedSpecific.y === 'number') {
        initial = clampFloatingCoords(savedSpecific.x, savedSpecific.y);
    } else if (savedKind && typeof savedKind.x === 'number' && typeof savedKind.y === 'number') {
        initial = clampFloatingCoords(savedKind.x, savedKind.y);
    } else {
        initial = computeCleanRightStackPosition(st);
    }

    const finalPos = avoidCollisionWithOpenWindows(stashId, initial);
    state.sessionWinCoords[stashId] = finalPos;
    return finalPos;
}

function applyMoveResult(res) {
    if (!res || !res.ok) return false;
    if (res.player) state.player = res.player;
    if (res.secondary) state.secondary = res.secondary;

    if (res.internalStashes && typeof res.internalStashes === 'object') {
        const currentIds = getOpenInternalStashIds();
        currentIds.forEach((id) => {
            if (res.internalStashes[id]) {
                state.internalStashes[id] = res.internalStashes[id];
            } else {
                closeInternalStashById(id);
            }
        });
    } else if (Object.prototype.hasOwnProperty.call(res, 'internalStash') && res.internalStash && res.internalStash.id) {
        if (state.internalStashes[res.internalStash.id]) {
            state.internalStashes[res.internalStash.id] = res.internalStash;
        }
    }

    if (studioState.open) {
        refreshStudioItemFromState(res.weaponItem);
    }
    state.pendingSyncRender = false;
    renderInventoryModal();
    renderPersistentHotbar();
    requestAnimationFrame(syncStageViewportToLua);
    return true;
}

function closeSlotContextMenu() {
    const menu = document.getElementById('slot-context-menu');
    if (menu) {
        menu.classList.add('hidden');
        menu.innerHTML = '';
    }
}

function countOwnedAttachmentInContainers(attItemName) {
    let total = 0;
    let firstSource = null;

    const scanMap = (containerId, itemsMap) => {
        if (!itemsMap) return;
        Object.keys(itemsMap).forEach((k) => {
            const it = itemsMap[k];
            if (it && it.name === attItemName && (Number(it.count) || 0) > 0) {
                total += Number(it.count) || 1;
                if (!firstSource) {
                    firstSource = { containerId, slot: Number(it.slot || k) };
                }
            }
        });
    };

    if (state.player && state.player.inventory) {
        scanMap('player', state.player.inventory);
    }
    getOpenInternalStashIds().forEach((id) => {
        const st = state.internalStashes[id];
        if (st && st.items) scanMap(st.id, st.items);
    });
    if (hasRealExternalContainer() && state.secondary && state.secondary.items) {
        scanMap(state.secondary.id, state.secondary.items);
    }
    return { total, firstSource };
}

function findCurrentItemInState(containerId, slotId) {
    if (!containerId) return null;
    if (containerId === 'player') {
        const inv = (state.player && state.player.inventory) || {};
        return inv[String(slotId)] || inv[slotId] || null;
    }
    if (containerId === 'equipment') {
        const eq = (state.player && state.player.equipment) || {};
        return eq[String(slotId)] || null;
    }
    if (state.internalStashes[containerId]) {
        const items = state.internalStashes[containerId].items || {};
        return items[String(slotId)] || items[slotId] || null;
    }
    if (state.secondary && containerId === state.secondary.id) {
        const items = state.secondary.items || {};
        return items[String(slotId)] || items[slotId] || null;
    }
    return null;
}

function hasWeaponAttachmentSupport(item) {
    if (!item || !item.weapon || !Array.isArray(item.attachmentSlots)) return false;
    return item.attachmentSlots.some((s) => s && s.supported === true);
}

async function openInspect3DOverlay(containerId, slotId, item) {
    if (!item || item.isVirtualKeyring) return;
    closeSlotContextMenu();
    closeSplitModal();

    const res = await postNUI('openInspect3D', { item });
    if (!res || !res.ok) return;

    studioState.open = true;
    studioState.containerId = containerId;
    studioState.slotId = slotId;
    studioState.item = item;
    studioState.dragging = false;

    document.querySelector('.inv-shell')?.classList.add('hidden-for-studio');
    document.getElementById('inspect-3d-overlay')?.classList.remove('hidden');
    renderStudio3DPanel();
}

function closeInspect3DOverlay(skipLua = false) {
    if (!studioState.open && document.getElementById('inspect-3d-overlay')?.classList.contains('hidden')) {
        return;
    }
    studioState.open = false;
    studioState.dragging = false;
    studioState.item = null;
    document.getElementById('inspect-3d-overlay')?.classList.add('hidden');
    document.querySelector('.inv-shell')?.classList.remove('hidden-for-studio');
    if (!skipLua) {
        postNUI('closeInspect3D').then(syncStageViewportToLua);
    }
}

function refreshStudioItemFromState(explicitWeaponItem) {
    if (!studioState.open) return;
    const latest = explicitWeaponItem || findCurrentItemInState(studioState.containerId, studioState.slotId);
    if (!latest) {
        closeInspect3DOverlay(false);
        return;
    }
    studioState.item = latest;
    renderStudio3DPanel();
}

function renderStudio3DPanel() {
    const item = studioState.item;
    if (!item) return;

    const isCustomizableGun = hasWeaponAttachmentSupport(item);
    const dur = item.metadata && item.metadata.durability !== undefined ? item.metadata.durability : 100;
    const serial = item.metadata && item.metadata.serial ? ` • Serie ${item.metadata.serial}` : '';
    const totalKg = (((item.weight || 0) * (item.count || 1)) / 1000).toFixed(2);

    document.getElementById('studio-eyebrow').textContent = isCustomizableGun
        ? 'BANCO ARMIERE 3D • PERSONALIZZAZIONE ACCESSORI'
        : 'ISPEZIONE OGGETTO 3D';
    document.getElementById('studio-item-title').textContent = (item.label || item.name).toUpperCase();
    document.getElementById('studio-item-sub').textContent = `${totalKg} kg • Integrità ${dur}%${serial}`;

    const headingEl = document.getElementById('studio-panel-heading');
    const badgeEl = document.getElementById('studio-panel-badge');
    const contentEl = document.getElementById('studio-panel-content');
    contentEl.innerHTML = '';

    if (item.weapon && Array.isArray(item.attachmentSlots) && item.attachmentSlots.length > 0) {
        headingEl.textContent = '🔧 ACCESSORI & MODULI ARMA';
        let installedCount = 0;
        let supportedCount = 0;

        item.attachmentSlots.forEach((slotInfo) => {
            if (slotInfo.supported) supportedCount++;
            if (slotInfo.installedItem) installedCount++;

            const card = document.createElement('div');
            card.className = 'att-slot-card';
            if (slotInfo.installedItem) card.classList.add('att-installed');
            if (!slotInfo.supported) card.classList.add('att-unsupported');

            if (!slotInfo.supported) {
                card.innerHTML = `
                    <div class="att-slot-top">
                        <span class="att-slot-name">${slotInfo.icon || '🔩'} ${slotInfo.label}</span>
                        <span class="att-status-tag">NON SUPPORTATO</span>
                    </div>
                    <div class="att-item-desc">Quest'arma non dispone di attacco per questo modulo.</div>
                `;
            } else if (slotInfo.installedItem) {
                card.innerHTML = `
                    <div class="att-slot-top">
                        <span class="att-slot-name">${slotInfo.icon || '🔩'} ${slotInfo.label}</span>
                        <span class="att-status-tag">✓ INSTALLATO</span>
                    </div>
                    <div class="att-action-row">
                        <span class="att-item-desc" style="color:#d1fae5; font-weight:700;">${slotInfo.installedLabel || slotInfo.expectedLabel}</span>
                        <button type="button" class="att-btn remove">✕ SMONTA</button>
                    </div>
                `;
                card.querySelector('.att-btn.remove').addEventListener('click', async () => {
                    const res = await postNUI('setWeaponAttachment', {
                        weaponContainer: studioState.containerId,
                        weaponSlot: Number(studioState.slotId),
                        attachSlot: slotInfo.slotId,
                        action: 'remove',
                        activeSecondaryId: state.secondary ? state.secondary.id : null,
                        activeInternalId: getPrimaryInternalStash()?.id || null,
                        activeInternalIds: getOpenInternalStashIds()
                    });
                    applyMoveResult(res);
                });
            } else {
                const avail = countOwnedAttachmentInContainers(slotInfo.expectedItem);
                card.innerHTML = `
                    <div class="att-slot-top">
                        <span class="att-slot-name">${slotInfo.icon || '🔩'} ${slotInfo.label}</span>
                        <span class="att-status-tag">SLOT LIBERO</span>
                    </div>
                    <div class="att-action-row">
                        <span class="att-item-desc">${avail.total > 0 ? `Disponibile: ${slotInfo.expectedLabel} (x${avail.total})` : `Richiede: ${slotInfo.expectedLabel}`}</span>
                        ${avail.total > 0 ? '<button type="button" class="att-btn install">+ MONTA</button>' : ''}
                    </div>
                `;
                const instBtn = card.querySelector('.att-btn.install');
                if (instBtn) {
                    instBtn.addEventListener('click', async () => {
                        const res = await postNUI('setWeaponAttachment', {
                            weaponContainer: studioState.containerId,
                            weaponSlot: Number(studioState.slotId),
                            attachSlot: slotInfo.slotId,
                            action: 'install',
                            sourceContainer: avail.firstSource ? avail.firstSource.containerId : null,
                            sourceSlot: avail.firstSource ? avail.firstSource.slot : null,
                            activeSecondaryId: state.secondary ? state.secondary.id : null,
                            activeInternalId: getPrimaryInternalStash()?.id || null,
                            activeInternalIds: getOpenInternalStashIds()
                        });
                        applyMoveResult(res);
                    });
                }
            }

            contentEl.appendChild(card);
        });

        badgeEl.textContent = supportedCount > 0 ? `${installedCount} / ${supportedCount} Montati` : 'Arma Standard';
    } else {
        headingEl.textContent = '📋 SCHEDA TECNICA OGGETTO';
        badgeEl.textContent = (item.category || 'OGGETTO').toUpperCase();

        const descCard = document.createElement('div');
        descCard.className = 'studio-info-block';
        descCard.innerHTML = `
            <p style="margin-bottom:10px;">${item.description || 'Oggetto utile per la sopravvivenza nella Zona.'}</p>
            <div class="studio-spec-row"><span>Quantità nello slot</span><strong>x${item.count || 1}</strong></div>
            <div class="studio-spec-row"><span>Peso complessivo</span><strong>${totalKg} kg</strong></div>
            <div class="studio-spec-row"><span>Condizione / Integrità</span><strong>${dur}%</strong></div>
            ${item.metadata && item.metadata.plate ? `<div class="studio-spec-row"><span>Targa Associata</span><strong>${item.metadata.plate}</strong></div>` : ''}
        `;
        contentEl.appendChild(descCard);

        if (Array.isArray(item.dismantlePreview) && item.dismantlePreview.length > 0) {
            const dismCard = document.createElement('div');
            dismCard.className = 'studio-info-block';
            const matsTxt = item.dismantlePreview.map((m) => `${m.icon || '🔩'} ${m.count}x ${m.label}`).join('<br/>');
            dismCard.innerHTML = `
                <div style="font-weight:800; color:#fbbf24; margin-bottom:6px;">🛠️ MATERIALI RICAVABILI (SCOMPONI)</div>
                <div>${matsTxt}</div>
            `;
            contentEl.appendChild(dismCard);
        }
    }
}

function isClientItemRepairable(item, dur) {
    if (!item || item.isVirtualKeyring) return false;
    if (dur >= 100) return false;
    if (item.canRepair === true) return true;
    if ((Number(item.armorBonus) || 0) > 0) return true;
    if (item.weapon === true) return true;
    const cat = String(item.category || '');
    if (cat === 'food' || cat === 'drink' || cat === 'medical' || cat === 'ammo') return false;
    return (Number(item.degrade) || 0) > 0 || item.name === 'gas_mask';
}

function computeDisplayEffectiveArmor(item, dur) {
    const bonus = Number(item && item.armorBonus) || 0;
    if (bonus <= 0) return null;
    const cleanDur = Math.max(0, Math.min(100, Number(dur) || 0));
    const eff = cleanDur > 0 ? Math.max(1, Math.round(bonus * (cleanDur / 100))) : 0;
    return { eff, max: bonus, broken: cleanDur <= 0 };
}

function openSlotContextMenu(e, containerId, slotId, item) {
    e.preventDefault();
    e.stopPropagation();
    if (!item) return;

    const menu = document.getElementById('slot-context-menu');
    if (!menu) return;

    menu.innerHTML = '';
    const dur = Math.round(item.metadata && item.metadata.durability !== undefined ? item.metadata.durability : 100);
    const armorStats = computeDisplayEffectiveArmor(item, dur);
    const armorMetaTag = armorStats
        ? ` • 🛡️ ${armorStats.eff}/${armorStats.max}`
        : '';
    const totalKg = (((item.weight || 0) * (item.count || 1)) / 1000).toFixed(2);
    const isVirtualKeyring = item.isVirtualKeyring === true;
    const isCurrencyToken = item.isCurrencyToken === true || String(item.name || '').startsWith('__currency_');
    const isPlayerInv = containerId === 'player';
    const isEquip = containerId === 'equipment';
    const isPlayerSide = isPlayerInv || isEquip;
    const isOwnedBagOrPouch = !!state.internalStashes[containerId];
    const isGroundDrop = String(containerId || '').startsWith('drop_');

    const header = document.createElement('div');
    header.className = 'ctx-header';
    const iconWrap = document.createElement('div');
    iconWrap.className = 'ctx-header-icon';
    iconWrap.appendChild(createItemIconElement(item, 'slot-icon'));
    const metaWrap = document.createElement('div');
    metaWrap.className = 'ctx-header-meta';
    const headerBadge = item.customBadge || (isVirtualKeyring ? '' : `(x${item.count || 1})`);
    const headerSub = isVirtualKeyring
        ? 'Portachiavi Persistente • 10 Slot'
        : (isCurrencyToken ? 'Valuta in Contenitore • Zero Peso / Auto-Accredito' : `${totalKg} kg • Integrità ${dur}%${armorMetaTag}`);
    metaWrap.innerHTML = `
        <div class="ctx-header-title">${item.label || item.name} ${headerBadge}</div>
        <div class="ctx-header-sub">${headerSub}</div>
    `;
    header.appendChild(iconWrap);
    header.appendChild(metaWrap);
    menu.appendChild(header);

    const addMenuButton = (icon, label, subText, extraClass, onClick, keepOpen = false) => {
        const btn = document.createElement('button');
        btn.type = 'button';
        btn.className = `ctx-item-btn ${extraClass || ''}`.trim();
        btn.innerHTML = `
            <div class="ctx-item-row">
                <span class="ctx-item-icon">${icon}</span>
                <span>${label}</span>
            </div>
            ${subText ? `<div class="ctx-item-sub">${subText}</div>` : ''}
        `;
        btn.addEventListener('click', (ev) => {
            ev.stopPropagation();
            if (!keepOpen) closeSlotContextMenu();
            onClick(btn);
        });
        menu.appendChild(btn);
        return btn;
    };

    if (isVirtualKeyring) {
        addMenuButton('🔑', 'Apri / Chiudi Portachiavi', 'Gestisci le 10 chiavi veicolo', '', () => {
            toggleKeyringDrawer();
        });
    } else if (isCurrencyToken) {
        addMenuButton('💰', 'Accredita Tutto nel Portafoglio', `Preleva ${item.customBadge || `x${item.count || 1}`} direttamente nel saldo in alto`, '', async () => {
            const res = await postNUI('moveItem', {
                fromContainer: containerId,
                fromSlot: Number(slotId),
                toContainer: 'player',
                toSlot: 1,
                autoFindSlot: true,
                count: item.count || 1,
                activeSecondaryId: state.secondary ? state.secondary.id : null,
                activeInternalId: getPrimaryInternalStash()?.id || null,
                activeInternalIds: getOpenInternalStashIds()
            });
            applyMoveResult(res);
        });
        if ((Number(item.count) || 1) > 1) {
            addMenuButton('✂️', 'Preleva Importo Specifico...', 'Scegli quanto prelevare nel tuo portafoglio', '', () => {
                openSplitModal({
                    fromContainer: containerId,
                    fromSlot: Number(slotId),
                    item,
                    maxCount: Number(item.count) || 1,
                    customAction: {
                        buttonLabel: '💰 ACCREDITA IMPORTO',
                        availLabel: `Disponibili: ${item.customBadge || `x${item.count}`}`,
                        onConfirm: async (pickedQty) => {
                            const res = await postNUI('moveItem', {
                                fromContainer: containerId,
                                fromSlot: Number(slotId),
                                toContainer: 'player',
                                toSlot: 1,
                                autoFindSlot: true,
                                count: pickedQty,
                                activeSecondaryId: state.secondary ? state.secondary.id : null,
                                activeInternalId: getPrimaryInternalStash()?.id || null,
                                activeInternalIds: getOpenInternalStashIds()
                            });
                            applyMoveResult(res);
                        }
                    }
                });
            });
        }
    } else {
        const canOpenBag = (item.hasBagStash || String(item.name || '').startsWith('backpack_')) && isPlayerSide;
        const canOpenAmmoPouch = (item.hasAmmoStash || String(item.name || '').startsWith('ammo_pouch_')) && isPlayerSide;
        const canUse = isPlayerSide && (isEquip || item.usable === true || !!item.equipSlot || !!item.weapon);

        if (canUse) {
            let useIcon = '⚡';
            let useLabel = 'Usa Oggetto';
            if (isEquip) {
                useIcon = '↩️';
                useLabel = 'Rimuovi Equipaggiamento';
            } else if (item.equipSlot) {
                useIcon = '🛡️';
                useLabel = 'Equipaggia';
            } else if (item.weapon) {
                useIcon = '🔫';
                useLabel = 'Impugna / Rinfodera';
            }
            addMenuButton(useIcon, useLabel, null, '', () => {
                const payloadSlot = isEquip ? String(slotId) : Number(slotId);
                postNUI('useItem', { slot: payloadSlot, name: item.name });
            });
        }

        if ((isPlayerSide || isOwnedBagOrPouch) && isClientItemRepairable(item, dur)) {
            const isArmorGear = (Number(item.armorBonus) || 0) > 0 || item.name === 'gas_mask';
            addMenuButton(
                '🔧',
                isArmorGear ? `Ripara Corazza / Protezione (${dur}%)` : `Ripara Integrità (${dur}%)`,
                isArmorGear
                    ? 'Usa Nastro Isolante, Stracci + Rottami o Cassetta Attrezzi'
                    : 'Usa Nastro Isolante, Rottami Metallici o Cassetta Attrezzi',
                '',
                async () => {
                    const res = await postNUI('repairItem', {
                        fromContainer: containerId,
                        fromSlot: isEquip ? String(slotId) : Number(slotId),
                        activeSecondaryId: state.secondary ? state.secondary.id : null,
                        activeInternalId: getPrimaryInternalStash()?.id || null,
                        activeInternalIds: getOpenInternalStashIds()
                    });
                    applyMoveResult(res);
                }
            );
        }

        if (item.name === 'radio' && isPlayerSide) {
            addMenuButton('📻', 'Accendi / Spegni Radio', 'Frequenza 104.7 FM', '', () => {
                postNUI('toggleEquippedRadio');
            });
        }

        if (canOpenBag) {
            addMenuButton('📂', 'Apri Scomparto Zaino', 'Mostra slot interni dello zaino', '', () => {
                openBagDrawer(containerId, isEquip ? String(slotId) : Number(slotId));
            });
        }

        if (canOpenAmmoPouch) {
            addMenuButton('🧨', 'Apri Borsello Munizioni', 'Mostra slot dedicati alle munizioni', '', () => {
                openAmmoPouchDrawer(containerId, isEquip ? String(slotId) : Number(slotId));
            });
        }

        const canModWeapon = hasWeaponAttachmentSupport(item);
        addMenuButton(
            canModWeapon ? '🔧' : '🔍',
            canModWeapon ? 'Personalizza & Visualizza 3D' : 'Visualizza in 3D',
            canModWeapon ? 'Silenziatore, caricatore, grip, mirini...' : 'Ruota e ispeziona il modello 3D',
            'ctx-accent-studio',
            () => {
                openInspect3DOverlay(containerId, slotId, item);
            }
        );

        if (canContainerLockSlots(containerId)) {
            const lockedNow = isItemSlotLocked(item);
            addMenuButton(
                lockedNow ? '🔓' : '🔒',
                lockedNow ? 'Sblocca Slot Preferito' : 'Blocca Slot nei Preferiti',
                'ALT + Click • Protegge da Ordina, Getta e Scomponi',
                '',
                () => {
                    toggleSlotFavoriteLock(containerId, slotId, item);
                }
            );
        }

        if (!isPlayerInv) {
            addMenuButton('🎒', 'Sposta nello Zaino', null, '', async () => {
                const qtyVal = parseInt(document.getElementById('move-qty').value, 10);
                const moveCount = isEquip ? 1 : ((!isNaN(qtyVal) && qtyVal > 0) ? qtyVal : (item.count || 1));
                const res = await postNUI('moveItem', {
                    fromContainer: containerId,
                    fromSlot: isEquip ? String(slotId) : Number(slotId),
                    toContainer: 'player',
                    toSlot: 1,
                    autoFindSlot: true,
                    count: moveCount,
                    activeSecondaryId: state.secondary ? state.secondary.id : null,
                    activeInternalId: getPrimaryInternalStash()?.id || null,
                    activeInternalIds: getOpenInternalStashIds()
                });
                applyMoveResult(res);
            });
        } else if (hasRealExternalContainer() || getOpenInternalStashIds().length > 0) {
            const defTarget = resolveDefaultTransferTarget('player', item);
            if (defTarget && defTarget.id && !String(defTarget.id).startsWith('drop_')) {
                const shortTgt = String(defTarget.label || 'Contenitore').split('•')[0].trim();
                addMenuButton('📦', `Sposta in ${shortTgt}`, null, '', async () => {
                    const qtyVal = parseInt(document.getElementById('move-qty').value, 10);
                    const moveCount = (!isNaN(qtyVal) && qtyVal > 0) ? qtyVal : (item.count || 1);
                    const res = await postNUI('moveItem', {
                        fromContainer: 'player',
                        fromSlot: Number(slotId),
                        toContainer: defTarget.id,
                        toSlot: 1,
                        autoFindSlot: true,
                        count: moveCount,
                        activeSecondaryId: state.secondary ? state.secondary.id : null,
                        activeInternalId: getPrimaryInternalStash()?.id || null,
                        activeInternalIds: getOpenInternalStashIds()
                    });
                    applyMoveResult(res);
                });
            }
        }

        const wornAmmoItem = state.player && state.player.equipment && state.player.equipment.ammo;
        const wornAmmoStashId = wornAmmoItem && wornAmmoItem.metadata && wornAmmoItem.metadata.ammoStashId;
        if (item.category === 'ammo' && wornAmmoItem && containerId !== wornAmmoStashId) {
            const defCheck = isPlayerInv ? resolveDefaultTransferTarget('player', item) : null;
            if (!defCheck || defCheck.id !== wornAmmoStashId) {
                addMenuButton('🧨', 'Sposta nella Giberna', wornAmmoItem.label || 'Borsello Munizioni', '', async () => {
                    const qtyVal = parseInt(document.getElementById('move-qty').value, 10);
                    const moveCount = (!isNaN(qtyVal) && qtyVal > 0) ? qtyVal : (item.count || 1);
                    const res = await postNUI('moveItem', {
                        fromContainer: containerId,
                        fromSlot: Number(slotId),
                        toContainer: 'equipment',
                        toSlot: 'ammo',
                        autoFindSlot: true,
                        count: moveCount,
                        activeSecondaryId: state.secondary ? state.secondary.id : null,
                        activeInternalId: getPrimaryInternalStash()?.id || null,
                        activeInternalIds: getOpenInternalStashIds()
                    });
                    applyMoveResult(res);
                });
            }
        }

        const isOwnedInternal = !!state.internalStashes[containerId];
        if (isPlayerSide || isOwnedInternal) {
            addMenuButton('🤝', 'Dai a Giocatore Vicino', 'Consegna direttamente mano-a-mano', '', () => {
                openGiveOrTradeModal('give', {
                    fromContainer: containerId,
                    fromSlot: isEquip ? String(slotId) : Number(slotId),
                    item
                });
            });
        }

        if (!isGroundDrop) {
            addMenuButton('🫳', 'Butta a Terra', null, '', async () => {
                const qtyVal = parseInt(document.getElementById('move-qty').value, 10);
                const dropCount = isEquip ? 1 : ((!isNaN(qtyVal) && qtyVal > 0) ? qtyVal : (item.count || 1));
                const res = await postNUI('dropToGround', {
                    fromContainer: containerId,
                    fromSlot: isEquip ? String(slotId) : Number(slotId),
                    count: dropCount,
                    activeSecondaryId: state.secondary ? state.secondary.id : null,
                    activeInternalId: getPrimaryInternalStash()?.id || null,
                    activeInternalIds: getOpenInternalStashIds()
                });
                applyMoveResult(res);
            });
        }

        if (Array.isArray(item.dismantlePreview) && item.dismantlePreview.length > 0) {
            const div = document.createElement('div');
            div.className = 'ctx-divider';
            menu.appendChild(div);

            const matsSummary = item.dismantlePreview.map((m) => `${m.count}x ${m.label}`).join(', ');
            let confirmArmed = false;
            addMenuButton(
                '🛠️',
                'Scomponi in Materiali',
                `Ricava: ${matsSummary}`,
                'ctx-danger',
                async (btnEl) => {
                    if (!confirmArmed) {
                        confirmArmed = true;
                        btnEl.classList.add('ctx-confirm-armed');
                        btnEl.querySelector('.ctx-item-row span:last-child').textContent = '⚠️ Clicca per Confermare';
                        return;
                    }
                    closeSlotContextMenu();
                    const res = await postNUI('dismantleItem', {
                        fromContainer: containerId,
                        fromSlot: isEquip ? String(slotId) : Number(slotId),
                        activeSecondaryId: state.secondary ? state.secondary.id : null,
                        activeInternalId: getPrimaryInternalStash()?.id || null,
                        activeInternalIds: getOpenInternalStashIds()
                    });
                    applyMoveResult(res);
                },
                true
            );
        }
    }

    menu.classList.remove('hidden');
    const mw = menu.offsetWidth || 248;
    const mh = menu.offsetHeight || 220;
    const posX = Math.min(window.innerWidth - mw - 10, Math.max(10, e.clientX + 4));
    const posY = Math.min(window.innerHeight - mh - 10, Math.max(10, e.clientY + 4));
    menu.style.left = `${posX}px`;
    menu.style.top = `${posY}px`;
}

async function toggleKeyringDrawer() {
    const existingKeys = findOpenStashByKind('keys');
    if (existingKeys) {
        closeInternalStashById(existingKeys.id);
        renderInventoryModal();
        return;
    }
    const res = await postNUI('openKeyringStash');
    if (res && res.ok) {
        if (res.player) state.player = res.player;
        if (res.internalStash) upsertOpenInternalStash(res.internalStash);
        renderInventoryModal();
    }
}

async function openBagDrawer(fromContainer, slot) {
    const res = await postNUI('openBackpackStash', {
        fromContainer,
        slot
    });
    if (res && res.ok) {
        if (res.player) state.player = res.player;
        if (res.internalStash) {
            if (state.internalStashes[res.internalStash.id]) {
                closeInternalStashById(res.internalStash.id);
            } else {
                upsertOpenInternalStash(res.internalStash);
            }
        }
        renderInventoryModal();
    }
}

async function openAmmoPouchDrawer(fromContainer, slot) {
    const res = await postNUI('openAmmoPouchStash', {
        fromContainer,
        slot
    });
    if (res && res.ok) {
        if (res.player) state.player = res.player;
        if (res.internalStash) {
            if (state.internalStashes[res.internalStash.id]) {
                closeInternalStashById(res.internalStash.id);
            } else {
                upsertOpenInternalStash(res.internalStash);
            }
        }
        renderInventoryModal();
    }
}

function resolveDefaultTransferTarget(fromContainer, item) {
    const fromInternalStash = state.internalStashes[fromContainer] || null;
    const hasExt = hasRealExternalContainer();

    if (fromInternalStash) {
        if (hasExt && state.internalShiftToExternal && state.secondary.id !== fromInternalStash.id) {
            return { id: state.secondary.id, label: state.secondary.label || 'Cassa Esterna' };
        }
        return { id: 'player', label: 'Zaino Sopravvissuto' };
    }

    const openKeys = findOpenStashByKind('keys');
    const openAmmo = findOpenStashByKind('ammo');
    const openBag = findOpenStashByKind('bag');

    if (fromContainer === 'player') {
        if (!hasExt) {
            if (item && item.name === 'vehicle_key' && openKeys) {
                return { id: openKeys.id, label: 'Portachiavi Auto' };
            }
            if (item && item.category === 'ammo' && openAmmo) {
                return { id: openAmmo.id, label: openAmmo.label || 'Giberna Munizioni' };
            }
            if (openBag) {
                return { id: openBag.id, label: openBag.label || 'Zaino Interno' };
            }
        }
        return {
            id: state.secondary ? state.secondary.id : 'drop_temp',
            label: hasExt ? (state.secondary.label || 'Contenitore Esterno') : 'A Terra'
        };
    }

    if (item && item.name === 'vehicle_key' && openKeys) {
        return { id: openKeys.id, label: 'Portachiavi Auto' };
    }
    if (item && item.category === 'ammo' && openAmmo) {
        return { id: openAmmo.id, label: openAmmo.label || 'Giberna Munizioni' };
    }
    return { id: 'player', label: 'Zaino Sopravvissuto' };
}

function showInspector(item, containerId, slotId, isPinned = false) {
    if (!isPinned && state.pinnedInspector) {
        return;
    }
    const box = document.getElementById('item-inspector');
    const dur = Math.round(item.metadata && item.metadata.durability !== undefined ? item.metadata.durability : 100);
    const armorStats = computeDisplayEffectiveArmor(item, dur);
    const armorTag = armorStats
        ? ` • 🛡️ ${armorStats.eff}/${armorStats.max}${armorStats.broken ? ' (ROTTA)' : ''}`
        : '';
    const totalKg = (((item.weight || 0) * (item.count || 1)) / 1000).toFixed(2);
    const slotTag = item.equipSlot && EQUIP_SLOT_META[item.equipSlot]
        ? ` • Slot ${EQUIP_SLOT_META[item.equipSlot].label}`
        : '';
    const isPlayerSide = (containerId === 'player' || containerId === 'equipment');
    const isOwnedInternal = !!state.internalStashes[containerId];
    const isVirtualKeyring = item.isVirtualKeyring === true;
    const canOpenBag = !isVirtualKeyring && (item.hasBagStash || (item.name && item.name.startsWith('backpack_'))) && isPlayerSide;
    const canOpenAmmoPouch = !isVirtualKeyring && (item.hasAmmoStash || (item.name && item.name.startsWith('ammo_pouch_'))) && isPlayerSide;
    const canToggleRadio = !isVirtualKeyring && item.name === 'radio' && isPlayerSide;
    const canRepair = (isPlayerSide || isOwnedInternal) && isClientItemRepairable(item, dur);
    const canUse = !isVirtualKeyring && isPlayerSide && (containerId === 'equipment' || item.usable === true || !!item.equipSlot || !!item.weapon);

    let useBtnLabel = '⚡ USA OGGETTO';
    if (containerId === 'equipment') {
        useBtnLabel = '↩️ RIMUOVI EQUIPAGGIAMENTO';
    } else if (item.equipSlot) {
        useBtnLabel = '🛡️ EQUIPAGGIA';
    } else if (item.weapon) {
        useBtnLabel = '🔫 IMPUGNA / RINFODERA';
    }

    const cacheKey = getItemCacheKey(item);
    const cachedUrl = itemImageCache.get(cacheKey);
    const iconHtml = (typeof cachedUrl === 'string')
        ? `<span class="insp-icon-wrap" data-item-img-key="${cacheKey}"><img src="${cachedUrl}" class="slot-icon-img" alt="" draggable="false" /></span>`
        : `<span class="insp-icon-wrap" data-item-img-key="${cacheKey}">${item.icon || '📦'}</span>`;

    box.innerHTML = `
        <div class="insp-title">
            <span>${iconHtml}${item.label} ${isVirtualKeyring ? '' : `(x${item.count || 1})`}</span>
            <span>${isVirtualKeyring ? '10 Slot Chiavi' : `${totalKg} kg • ${dur}%${armorTag}${slotTag}`}</span>
        </div>
        <div class="insp-desc">${item.description || 'Oggetto utile per la sopravvivenza.'}</div>
        ${(canUse || canRepair || canOpenBag || canOpenAmmoPouch || canToggleRadio || isVirtualKeyring || hasWeaponAttachmentSupport(item)) ? `
            <div style="display:flex; gap:6px; flex-wrap:wrap; margin-top:6px;">
                ${hasWeaponAttachmentSupport(item) ? '<button id="insp-mod-weapon" class="take-all-btn">🔧 PERSONALIZZA ARMA 3D</button>' : ''}
                ${canRepair ? `<button id="insp-repair-item" class="take-all-btn">🛠️ RIPARA (${dur}%)</button>` : ''}
                ${canUse ? `<button id="insp-use-item" class="take-all-btn">${useBtnLabel}</button>` : ''}
                ${canToggleRadio ? '<button id="insp-toggle-radio" class="take-all-btn">📻 ACCENDI / SPEGNI 104.7 FM</button>' : ''}
                ${canOpenBag ? '<button id="insp-open-bag" class="take-all-btn">📂 APRI SCOMPARTO ZAINO</button>' : ''}
                ${canOpenAmmoPouch ? '<button id="insp-open-ammo-pouch" class="take-all-btn">🧨 APRI BORSELLO MUNIZIONI</button>' : ''}
                ${isVirtualKeyring ? '<button id="insp-open-keyring" class="take-all-btn">🔑 APRI PORTACHIAVI (10 SLOT)</button>' : ''}
            </div>
        ` : ''}
    `;

    const modWepBtn = document.getElementById('insp-mod-weapon');
    if (modWepBtn) {
        modWepBtn.addEventListener('click', () => {
            openInspect3DOverlay(containerId, slotId, item);
        });
    }

    if (canRepair) {
        const repBtn = document.getElementById('insp-repair-item');
        if (repBtn) {
            repBtn.addEventListener('click', async () => {
                state.pinnedInspector = null;
                const res = await postNUI('repairItem', {
                    fromContainer: containerId,
                    fromSlot: containerId === 'equipment' ? String(slotId) : Number(slotId),
                    activeSecondaryId: state.secondary ? state.secondary.id : null,
                    activeInternalId: getPrimaryInternalStash()?.id || null,
                    activeInternalIds: getOpenInternalStashIds()
                });
                applyMoveResult(res);
            });
        }
    }

    if (canUse) {
        const useBtn = document.getElementById('insp-use-item');
        if (useBtn) {
            useBtn.addEventListener('click', () => {
                const payloadSlot = containerId === 'equipment' ? String(slotId) : Number(slotId);
                state.pinnedInspector = null;
                postNUI('useItem', { slot: payloadSlot, name: item.name });
            });
        }
    }

    if (canToggleRadio) {
        const radBtn = document.getElementById('insp-toggle-radio');
        if (radBtn) {
            radBtn.addEventListener('click', () => {
                postNUI('toggleEquippedRadio');
            });
        }
    }

    if (canOpenBag) {
        const btn = document.getElementById('insp-open-bag');
        if (btn) {
            btn.addEventListener('click', () => {
                openBagDrawer(containerId, containerId === 'equipment' ? String(slotId) : Number(slotId));
            });
        }
    }

    if (canOpenAmmoPouch) {
        const aBtn = document.getElementById('insp-open-ammo-pouch');
        if (aBtn) {
            aBtn.addEventListener('click', () => {
                openAmmoPouchDrawer(containerId, containerId === 'equipment' ? String(slotId) : Number(slotId));
            });
        }
    }

    if (isVirtualKeyring) {
        const kBtn = document.getElementById('insp-open-keyring');
        if (kBtn) {
            kBtn.addEventListener('click', () => {
                toggleKeyringDrawer();
            });
        }
    }
}

function isSplitModalOpen() {
    const el = document.getElementById('split-qty-modal');
    return !!(el && !el.classList.contains('hidden'));
}

function closeSplitModal() {
    splitModalCtx = null;
    const el = document.getElementById('split-qty-modal');
    if (el) el.classList.add('hidden');
}

function getSplitModalMaxCount(ctx) {
    if (!ctx) return 1;
    if (typeof ctx.maxCount === 'number' && ctx.maxCount > 0) {
        return Math.max(1, Math.floor(ctx.maxCount));
    }
    return Math.max(1, Number(ctx.item && ctx.item.count) || 1);
}

function syncSplitQtyValue(rawVal) {
    if (!splitModalCtx) return 1;
    const maxC = getSplitModalMaxCount(splitModalCtx);
    const clamped = Math.max(1, Math.min(maxC, Math.floor(Number(rawVal) || 1)));
    const inp = document.getElementById('split-qty-input');
    const sld = document.getElementById('split-qty-slider');
    const divBtn = document.getElementById('btn-split-divide');
    if (inp) inp.value = String(clamped);
    if (sld) sld.value = String(clamped);
    if (divBtn) {
        divBtn.disabled = (maxC <= 1 || clamped >= maxC || splitModalCtx.fromContainer === 'equipment' || !!splitModalCtx.customAction);
    }
    return clamped;
}

function openSplitModal(ctx) {
    if (!ctx || !ctx.item || ctx.item.isVirtualKeyring) return;
    splitModalCtx = ctx;
    const item = ctx.item;
    const maxC = getSplitModalMaxCount(ctx);
    const defaultQty = ctx.initialQty
        ? Math.max(1, Math.min(maxC, Math.floor(Number(ctx.initialQty) || 1)))
        : (maxC > 1 ? Math.floor(maxC / 2) : 1);

    const iconWrap = document.getElementById('split-item-icon');
    if (iconWrap) {
        iconWrap.innerHTML = '';
        iconWrap.appendChild(createItemIconElement(item, 'slot-icon'));
    }
    document.getElementById('split-item-title').textContent = item.label || item.name;
    document.getElementById('split-item-avail').textContent = (ctx.customAction && ctx.customAction.availLabel)
        ? ctx.customAction.availLabel
        : `Disponibili nello slot: x${maxC}`;

    const inp = document.getElementById('split-qty-input');
    const sld = document.getElementById('split-qty-slider');
    inp.min = '1';
    inp.max = String(maxC);
    sld.min = '1';
    sld.max = String(maxC);

    const transferBtn = document.getElementById('btn-split-transfer');
    const divideBtn = document.getElementById('btn-split-divide');

    if (ctx.customAction) {
        transferBtn.classList.remove('hidden');
        transferBtn.textContent = ctx.customAction.buttonLabel || '📦 CONFERMA QUANTITÀ';
        divideBtn.classList.add('hidden');
    } else if (ctx.explicitTarget) {
        const sameSlot = ctx.fromContainer === ctx.explicitTarget.toContainer
            && String(ctx.fromSlot) === String(ctx.explicitTarget.toSlot)
            && !ctx.explicitTarget.autoFindSlot;
        transferBtn.classList.toggle('hidden', sameSlot);
        transferBtn.textContent = '📦 SPOSTA QUI';
        divideBtn.classList.toggle('hidden', !sameSlot && ctx.fromContainer !== ctx.explicitTarget.toContainer);
    } else {
        const defTarget = resolveDefaultTransferTarget(ctx.fromContainer, item);
        const shortLbl = String(defTarget.label || 'DESTINAZIONE').split('•')[0].trim().slice(0, 18).toUpperCase();
        transferBtn.classList.remove('hidden');
        transferBtn.textContent = `📦 SPOSTA ➔ ${shortLbl}`;
        divideBtn.classList.remove('hidden');
    }

    syncSplitQtyValue(defaultQty);

    const overlay = document.getElementById('split-qty-modal');
    overlay.classList.remove('hidden');
    requestAnimationFrame(() => {
        inp.focus();
        inp.select();
    });
}

async function executeSplitTransfer(mode) {
    if (!splitModalCtx) return;
    const ctx = splitModalCtx;
    const qty = syncSplitQtyValue(document.getElementById('split-qty-input').value);
    closeSplitModal();

    if (ctx.customAction && typeof ctx.customAction.onConfirm === 'function') {
        await ctx.customAction.onConfirm(qty);
        return;
    }

    let payload = null;
    if (mode === 'divide') {
        if (ctx.fromContainer === 'equipment') return;
        payload = {
            fromContainer: ctx.fromContainer,
            fromSlot: Number(ctx.fromSlot),
            toContainer: ctx.fromContainer,
            toSlot: 1,
            splitToEmptySlot: true,
            count: qty,
            activeSecondaryId: state.secondary ? state.secondary.id : null,
            activeInternalId: getPrimaryInternalStash()?.id || null,
            activeInternalIds: getOpenInternalStashIds()
        };
    } else if (ctx.explicitTarget) {
        payload = {
            fromContainer: ctx.fromContainer,
            fromSlot: ctx.fromContainer === 'equipment' ? String(ctx.fromSlot) : Number(ctx.fromSlot),
            toContainer: ctx.explicitTarget.toContainer,
            toSlot: ctx.explicitTarget.toSlot,
            autoFindSlot: !!ctx.explicitTarget.autoFindSlot,
            count: qty,
            activeSecondaryId: state.secondary ? state.secondary.id : null,
            activeInternalId: getPrimaryInternalStash()?.id || null,
            activeInternalIds: getOpenInternalStashIds()
        };
    } else {
        const defTarget = resolveDefaultTransferTarget(ctx.fromContainer, ctx.item);
        payload = {
            fromContainer: ctx.fromContainer,
            fromSlot: ctx.fromContainer === 'equipment' ? String(ctx.fromSlot) : Number(ctx.fromSlot),
            toContainer: defTarget.id,
            toSlot: 1,
            autoFindSlot: true,
            count: qty,
            activeSecondaryId: state.secondary ? state.secondary.id : null,
            activeInternalId: getPrimaryInternalStash()?.id || null,
            activeInternalIds: getOpenInternalStashIds()
        };
    }

    const res = await postNUI('moveItem', payload);
    applyMoveResult(res);
}

let shiftTransferChain = Promise.resolve();

function quickTransferShiftClick(fromContainer, fromSlot, item) {
    if (!state.player || !state.secondary || !state.secondary.id) return;
    if (fromContainer === 'equipment' || (item && item.isVirtualKeyring)) return;

    const target = resolveDefaultTransferTarget(fromContainer, item);
    if (!target || !target.id || target.id === fromContainer) return;

    const qtyVal = parseInt(document.getElementById('move-qty').value, 10);
    const moveCount = (!isNaN(qtyVal) && qtyVal > 0) ? qtyVal : (item.count || 1);
    const activeSecId = state.secondary.id;

    shiftTransferChain = shiftTransferChain.then(async () => {
        const res = await postNUI('moveItem', {
            fromContainer: fromContainer,
            fromSlot: Number(fromSlot),
            toContainer: target.id,
            toSlot: 1,
            autoFindSlot: true,
            count: moveCount,
            activeSecondaryId: (state.secondary && state.secondary.id) || activeSecId,
            activeInternalId: getPrimaryInternalStash()?.id || null,
            activeInternalIds: getOpenInternalStashIds()
        });

        applyMoveResult(res);
    }).catch(() => {});
}

const previewStage = document.getElementById('char-preview-stage');
const previewKey = 'arcane_inventory_preview_v1';
const previewChoices = [...document.querySelectorAll('[data-preview-choice]')];
let previewChoice = null;
try {
    let saved = localStorage.getItem(previewKey);
    if (saved === 'dynamic') {
        saved = 'integrated';
        previewChoice = saved;
        localStorage.setItem(previewKey, saved);
    }
    if (previewChoices.some(btn => btn.dataset.previewChoice === saved)) previewChoice = saved;
} catch (_) {}

function isLiveMode(mode) {
    return mode === 'integrated';
}

function setPreviewReady(active, reason = '') {
    document.body.classList.toggle('preview-live', active);
    if (!active) previewRotate.dragging = false;
    const hint = document.getElementById('preview-hint');
    const controls = 'Trascina per ruotare · Rotella per zoom · Doppio clic per reset';
    hint.textContent = active ? controls : reason;
    hint.hidden = !hint.textContent;
}

function syncStageViewportToLua() {
    const mode = previewChoice || (customWorkspaces.has(getResolvedHudTheme()) ? 'static' : 'anatomy');
    document.body.dataset.preview = mode;
    document.body.classList.toggle('preview-model', mode !== 'anatomy');
    previewChoices.forEach(btn => btn.setAttribute('aria-pressed', String(mode === btn.dataset.previewChoice)));
    const rect = previewStage.getBoundingClientRect();
    const enabled = isLiveMode(mode) && rect.width > 0 && rect.height > 0 && !studioState.open
        && document.getElementById('trade-overlay').classList.contains('hidden');
    if (!enabled) setPreviewReady(false);
    postNUI('setPreviewViewport', {
        enabled,
        cx: (rect.left + rect.width * 0.5) / innerWidth,
        cy: (rect.top + rect.height * 0.5) / innerHeight,
        hr: rect.height / innerHeight
    }).catch(() => setPreviewReady(false));
}

previewChoices.forEach(btn => btn.addEventListener('click', () => {
    if (previewChoice !== btn.dataset.previewChoice) setPreviewReady(false);
    previewChoice = btn.dataset.previewChoice;
    try { localStorage.setItem(previewKey, previewChoice); } catch (_) {}
    syncStageViewportToLua();
}));

function canControlPreview(e) {
    return document.body.classList.contains('preview-live') && !drag.pending && !drag.active
        && !e.target.closest('.anatomy-node,button');
}
previewStage.addEventListener('mousedown', e => {
    if (e.button !== 0 || !canControlPreview(e)) return;
    e.preventDefault();
    previewRotate.dragging = true;
    previewRotate.lastX = e.clientX;
});
previewStage.addEventListener('wheel', e => {
    if (!canControlPreview(e)) return;
    e.preventDefault();
    postNUI('zoomPreview', { step: -Math.sign(e.deltaY) });
}, { passive: false });
previewStage.addEventListener('dblclick', e => {
    if (canControlPreview(e)) postNUI('zoomPreview', { reset: true });
});
window.addEventListener('blur', () => { previewRotate.dragging = false; });
window.addEventListener('message', ({data}) => {
    if (data?.action === 'previewStatus' && isLiveMode(previewChoice)) {
        setPreviewReady(!!data.active, data.reason || '');
    }
});
new ResizeObserver(() => requestAnimationFrame(syncStageViewportToLua)).observe(previewStage);
new MutationObserver(() => requestAnimationFrame(syncStageViewportToLua))
    .observe(document.getElementById('trade-overlay'), {attributes:true, attributeFilter:['class']});


window.addEventListener('resize', () => {
    syncStageViewportToLua();
    document.querySelectorAll('.floating-stash-win').forEach((winEl) => {
        const sid = winEl.dataset.stashId;
        const curX = parseFloat(winEl.style.left) || 40;
        const curY = parseFloat(winEl.style.top) || 40;
        const clamped = clampFloatingCoords(curX, curY, winEl.offsetWidth || FLOAT_WIN_WIDTH, 54);
        winEl.style.left = `${clamped.x}px`;
        winEl.style.top = `${clamped.y}px`;
        if (sid && state.sessionWinCoords[sid]) {
            state.sessionWinCoords[sid] = clamped;
        }
    });
});

function renderPersistentHotbar() {
    const wrap = document.getElementById('persistent-hotbar');
    const col = document.getElementById('persistent-hotbar-slots');
    const invModalOpen = !document.getElementById('inventory-modal').classList.contains('hidden');

    const shouldShow = state.hudVisible && !invModalOpen && state.player != null;
    wrap.classList.toggle('hidden', !shouldShow);
    if (!shouldShow) return;

    col.innerHTML = '';
    const inv = (state.player && state.player.inventory) || {};

    for (let s = 1; s <= 5; s++) {
        const item = inv[String(s)] || inv[s] || null;
        const slotEl = document.createElement('div');
        slotEl.className = 'hud-hotbar-slot';
        if (state.activeHotbarFlashSlot === s) {
            slotEl.classList.add('active-flash');
        }

        const hk = document.createElement('span');
        hk.className = 'slot-hotkey';
        hk.textContent = s;
        slotEl.appendChild(hk);

        if (item) {
            slotEl.classList.add('slot-occupied');
            slotEl.dataset.itemCat = String(item.category || (item.weapon ? 'weapon' : 'misc'));
            if ((item.count || 1) > 1) {
                const cnt = document.createElement('span');
                cnt.className = 'slot-count';
                cnt.textContent = `x${item.count}`;
                slotEl.appendChild(cnt);
            }

            slotEl.appendChild(createItemIconElement(item, 'slot-icon'));

            const dur = item.metadata && item.metadata.durability !== undefined ? item.metadata.durability : 100;
            const durWrap = document.createElement('div');
            durWrap.className = 'slot-durability';
            const durBar = document.createElement('div');
            durBar.style.width = `${Math.max(0, Math.min(100, dur))}%`;
            durBar.style.background = durabilityColor(dur);
            durWrap.appendChild(durBar);
            slotEl.appendChild(durWrap);
        }

        col.appendChild(slotEl);
    }
}

const ghostEl = document.getElementById('drag-ghost');

function highlightCompatibleEquipSlot(equipSlotName, enable, draggedItem = null) {
    const isVehKey = !!(draggedItem && draggedItem.name === 'vehicle_key');
    const hasWornAmmo = !!(state.player && state.player.equipment && state.player.equipment.ammo);
    const isAmmoToWornPouch = !!(draggedItem && draggedItem.category === 'ammo' && hasWornAmmo);
    document.querySelectorAll('.inv-slot[data-container="equipment"]').forEach((el) => {
        const matchSlot = (equipSlotName && el.dataset.slot === equipSlotName)
            || (isVehKey && el.dataset.slot === 'keys')
            || (isAmmoToWornPouch && el.dataset.slot === 'ammo');
        if (enable && matchSlot) {
            el.classList.add('slot-compatible');
        } else {
            el.classList.remove('slot-compatible');
        }
    });
    const stageEl = document.getElementById('char-preview-stage');
    if (stageEl) {
        stageEl.classList.toggle('stage-compatible', !!(enable && (equipSlotName || isVehKey || isAmmoToWornPouch)));
    }
}

function cleanupDragState() {
    if (drag.originEl) drag.originEl.classList.remove('slot-dragging-origin');
    if (drag.hoveredSlotEl) drag.hoveredSlotEl.classList.remove('slot-hover');
    highlightCompatibleEquipSlot(null, false);
    ghostEl.classList.add('hidden');
    ghostEl.innerHTML = '';
    drag.pending = false;
    drag.active = false;
    drag.ctrlSplit = false;
    drag.sourceContainer = null;
    drag.sourceSlot = null;
    drag.item = null;
    drag.originEl = null;
    drag.hoveredSlotEl = null;
}

window.addEventListener('mousemove', (e) => {
    if (mainPanelDrag.active && mainPanelDrag.panelEl) {
        const rawDeltaX = e.clientX - mainPanelDrag.startX;
        const rawDeltaY = e.clientY - mainPanelDrag.startY;
        if (!mainPanelDrag.moved && Math.hypot(rawDeltaX, rawDeltaY) < 4) {
            return;
        }
        if (!mainPanelDrag.moved) {
            mainPanelDrag.moved = true;
            mainPanelDrag.panelEl.classList.add('panel-is-dragging');
            closeSlotContextMenu();
        }
        const wantDx = mainPanelDrag.startDx + rawDeltaX;
        const wantDy = mainPanelDrag.startDy + rawDeltaY;
        const { dx, dy } = clampPanelOffset(
            mainPanelDrag.natLeft,
            mainPanelDrag.natTop,
            mainPanelDrag.width,
            mainPanelDrag.height,
            wantDx,
            wantDy,
            true
        );
        mainPanelDrag.panelEl.__appliedDx = dx;
        mainPanelDrag.panelEl.__appliedDy = dy;
        if (mainPanelDrag.panelEl.id === 'inv-panel-equipment' && isLiveMode(previewChoice)) requestAnimationFrame(syncStageViewportToLua);
        mainPanelDrag.panelEl.style.transform = (dx === 0 && dy === 0) ? '' : `translate3d(${dx}px, ${dy}px, 0)`;
        return;
    }

    if (floatingWinDrag.active && floatingWinDrag.winEl) {
        const rawX = e.clientX - floatingWinDrag.offsetX;
        const rawY = e.clientY - floatingWinDrag.offsetY;
        const clamped = clampFloatingCoords(rawX, rawY, floatingWinDrag.winEl.offsetWidth || FLOAT_WIN_WIDTH, 54);
        floatingWinDrag.winEl.style.left = `${clamped.x}px`;
        floatingWinDrag.winEl.style.top = `${clamped.y}px`;
        if (floatingWinDrag.stashId) {
            state.sessionWinCoords[floatingWinDrag.stashId] = clamped;
        }
        if (floatingWinDrag.posKey) {
            floatWinPositions[floatingWinDrag.posKey] = clamped;
        }
        if (floatingWinDrag.kindKey) {
            floatWinPositions[floatingWinDrag.kindKey] = clamped;
        }
        return;
    }

    if (studioState.open && studioState.dragging) {
        const dx = e.clientX - studioState.lastX;
        const dy = e.clientY - studioState.lastY;
        studioState.lastX = e.clientX;
        studioState.lastY = e.clientY;
        if (Math.abs(dx) > 0 || Math.abs(dy) > 0) {
            postNUI('rotateInspect3D', { deltaX: dx, deltaY: dy });
        }
        return;
    }

    if (previewRotate.dragging) {
        const dx = e.clientX - previewRotate.lastX;
        previewRotate.lastX = e.clientX;
        if (Math.abs(dx) > 0) {
            postNUI('rotatePreview', { deltaX: dx });
        }
        return;
    }

    if (!drag.pending && !drag.active) return;

    if (drag.pending && !drag.active) {
        const dist = Math.hypot(e.clientX - drag.startX, e.clientY - drag.startY);
        if (dist < 5) return;

        drag.active = true;
        if (drag.originEl) drag.originEl.classList.add('slot-dragging-origin');
        ghostEl.innerHTML = '';
        ghostEl.appendChild(createItemIconElement(drag.item, 'slot-icon'));
        const ghostLbl = document.createElement('div');
        ghostLbl.className = 'slot-label';
        ghostLbl.textContent = drag.item.label || drag.item.name;
        ghostEl.appendChild(ghostLbl);
        ghostEl.classList.remove('hidden');
        if (drag.item.equipSlot || drag.item.name === 'vehicle_key' || drag.item.category === 'ammo') {
            highlightCompatibleEquipSlot(drag.item.equipSlot, true, drag.item);
        }
    }

    if (drag.active) {
        ghostEl.style.left = `${e.clientX}px`;
        ghostEl.style.top = `${e.clientY}px`;

        const under = document.elementFromPoint(e.clientX, e.clientY);
        const slotEl = under ? under.closest('.inv-slot') : null;

        if (drag.hoveredSlotEl && drag.hoveredSlotEl !== slotEl) {
            drag.hoveredSlotEl.classList.remove('slot-hover');
        }
        if (slotEl) {
            slotEl.classList.add('slot-hover');
        }
        drag.hoveredSlotEl = slotEl;
    }
});

window.addEventListener('mousedown', (e) => {
    if (!e.target.closest('#slot-context-menu')) {
        closeSlotContextMenu();
    }
    if (!e.target.closest('#hud-theme-picker')) {
        closeHudThemePopover();
    }
    if (state.pinnedInspector && !e.target.closest('.inv-slot') && !e.target.closest('#item-inspector') && !e.target.closest('#slot-context-menu')) {
        state.pinnedInspector = null;
    }

    if (e.button === 0) {
        const panelEl = e.target.closest('[data-layout-panel]');
        if (panelEl && !e.target.closest('.inv-slot')) {
            focusMainPanelDOMOnly(panelEl.dataset.layoutPanel);
        }
        const handleEl = e.target.closest('[data-panel-drag-handle]');
        if (handleEl && !uiLayout.locked && !e.target.closest('button, input, select, textarea, a, label, .inv-slot, .hud-theme-picker')) {
            const pId = handleEl.dataset.panelDragHandle;
            const targetPanel = document.querySelector(`[data-layout-panel="${pId}"]`);
            if (targetPanel && !targetPanel.classList.contains('hidden')) {
                const curDx = Number(targetPanel.__appliedDx) || 0;
                const curDy = Number(targetPanel.__appliedDy) || 0;
                const rect = targetPanel.getBoundingClientRect();
                if (rect && rect.width > 0 && rect.height > 0) {
                    mainPanelDrag.active = true;
                    mainPanelDrag.moved = false;
                    mainPanelDrag.panelId = pId;
                    mainPanelDrag.panelEl = targetPanel;
                    mainPanelDrag.startX = e.clientX;
                    mainPanelDrag.startY = e.clientY;
                    mainPanelDrag.startDx = curDx;
                    mainPanelDrag.startDy = curDy;
                    mainPanelDrag.natLeft = rect.left - curDx;
                    mainPanelDrag.natTop = rect.top - curDy;
                    mainPanelDrag.width = rect.width;
                    mainPanelDrag.height = rect.height;
                }
            }
        }
    }
});

window.addEventListener('mouseup', async (e) => {
    if (mainPanelDrag.active) {
        const wasMoved = mainPanelDrag.moved;
        const pId = mainPanelDrag.panelId;
        const pEl = mainPanelDrag.panelEl;
        if (pEl) pEl.classList.remove('panel-is-dragging');
        mainPanelDrag.active = false;
        mainPanelDrag.moved = false;
        mainPanelDrag.panelId = null;
        mainPanelDrag.panelEl = null;

        if (wasMoved && pId && pEl) {
            const dx = Number(pEl.__appliedDx) || 0;
            const dy = Number(pEl.__appliedDy) || 0;
            const vw = Math.max(1, window.innerWidth || 1920);
            const vh = Math.max(1, window.innerHeight || 1080);
            uiLayout.panels = toPlainObject(uiLayout.panels);
            if (dx === 0 && dy === 0) {
                delete uiLayout.panels[panelStorageKey(pId)];
            } else {
                uiLayout.panels[panelStorageKey(pId)] = {
                    dxPct: Number((dx / vw).toFixed(5)),
                    dyPct: Number((dy / vh).toFixed(5))
                };
            }
            persistUILayout(false);
            requestAnimationFrame(syncStageViewportToLua);
        }
        if (state.pendingSyncRender) {
            state.pendingSyncRender = false;
            renderInventoryModal();
        }
        return;
    }

    if (floatingWinDrag.active) {
        floatingWinDrag.active = false;
        floatingWinDrag.winEl = null;
        saveFloatWinPositions();
        if (state.pendingSyncRender) {
            state.pendingSyncRender = false;
            renderInventoryModal();
        }
        return;
    }

    if (studioState.dragging) {
        studioState.dragging = false;
        return;
    }

    if (previewRotate.dragging) {
        previewRotate.dragging = false;
        return;
    }

    if (!drag.pending && !drag.active) return;

    const wasActive = drag.active;
    const wasCtrlSplit = drag.ctrlSplit;
    const srcContainer = drag.sourceContainer;
    const srcSlot = drag.sourceSlot;
    const srcItem = drag.item;

    const under = document.elementFromPoint(e.clientX, e.clientY);
    let targetSlotEl = under ? under.closest('.inv-slot') : null;
    if (!targetSlotEl && under && srcItem && under.closest('#char-preview-stage')) {
        if (srcItem.equipSlot) {
            targetSlotEl = document.querySelector(`.inv-slot[data-container="equipment"][data-slot="${srcItem.equipSlot}"]`);
        } else if (srcItem.name === 'vehicle_key') {
            targetSlotEl = document.querySelector('.inv-slot[data-container="equipment"][data-slot="keys"]');
        } else if (srcItem.category === 'ammo' && state.player && state.player.equipment && state.player.equipment.ammo) {
            targetSlotEl = document.querySelector('.inv-slot[data-container="equipment"][data-slot="ammo"]');
        }
    }

    let autoFindTargetContainer = null;
    if (!targetSlotEl && under && srcItem) {
        const floatWinEl = under.closest('.floating-stash-win');
        if (floatWinEl && floatWinEl.dataset.stashId && srcContainer !== floatWinEl.dataset.stashId) {
            autoFindTargetContainer = floatWinEl.dataset.stashId;
        } else if (under.closest('#secondary-column-card') && state.secondary && state.secondary.id && srcContainer !== state.secondary.id) {
            autoFindTargetContainer = state.secondary.id;
        } else if (under.closest('.backpack-column') && srcContainer !== 'player' && srcContainer !== 'equipment') {
            autoFindTargetContainer = 'player';
        }
    }

    cleanupDragState();

    if (!wasActive && srcItem) {
        if (state.pendingSyncRender) {
            state.pendingSyncRender = false;
            renderInventoryModal();
        }
        if (wasCtrlSplit && !srcItem.isVirtualKeyring) {
            openSplitModal({
                fromContainer: srcContainer,
                fromSlot: srcSlot,
                item: srcItem,
                explicitTarget: null
            });
            return;
        }
        state.pinnedInspector = { containerId: srcContainer, slotId: srcSlot };
        showInspector(srcItem, srcContainer, srcSlot, true);
        return;
    }

    if (!wasActive || (!targetSlotEl && !autoFindTargetContainer) || !srcItem) {
        if (state.pendingSyncRender) {
            state.pendingSyncRender = false;
            renderInventoryModal();
        }
        return;
    }

    const toContainer = targetSlotEl ? targetSlotEl.dataset.container : autoFindTargetContainer;
    const rawToSlot = targetSlotEl ? targetSlotEl.dataset.slot : '1';
    const toSlot = toContainer === 'equipment' ? rawToSlot : parseInt(rawToSlot, 10);

    if (targetSlotEl && srcContainer === toContainer && String(srcSlot) === String(toSlot)) return;

    if (wasCtrlSplit && !srcItem.isVirtualKeyring) {
        openSplitModal({
            fromContainer: srcContainer,
            fromSlot: srcSlot,
            item: srcItem,
            explicitTarget: {
                toContainer,
                toSlot,
                autoFindSlot: !targetSlotEl && !!autoFindTargetContainer
            }
        });
        return;
    }

    const qtyVal = parseInt(document.getElementById('move-qty').value, 10);
    const moveCount = (!isNaN(qtyVal) && qtyVal > 0) ? qtyVal : (srcItem.count || 1);

    const res = await postNUI('moveItem', {
        fromContainer: srcContainer,
        fromSlot: srcSlot,
        toContainer: toContainer,
        toSlot: toSlot,
        autoFindSlot: !targetSlotEl && !!autoFindTargetContainer,
        count: moveCount,
        activeSecondaryId: state.secondary ? state.secondary.id : null,
        activeInternalId: getPrimaryInternalStash()?.id || null,
        activeInternalIds: getOpenInternalStashIds()
    });

    applyMoveResult(res);
});

function resolveSecondaryBannerMeta(sec, hasAnyItem) {
    const id = String((sec && sec.id) || '').toLowerCase();
    const rawLabel = String((sec && sec.label) || 'A Terra').trim();
    const lowLabel = rawLabel.toLowerCase();
    const isPersistent = id.startsWith('stash_');

    if (id.startsWith('psearch_')) {
        const isDownedCorpse = lowLabel.includes('corpo');
        return {
            icon: isDownedCorpse ? '💀' : '🔍',
            eyebrow: isDownedCorpse ? 'PERQUISIZIONE CORPO & EQUIPAGGIAMENTO' : 'PERQUISIZIONE RP IN TEMPO REALE',
            title: rawLabel.toUpperCase(),
            theme: 'corpse'
        };
    }

    if (id.startsWith('stash_trunk_') || lowLabel.includes('bagagliaio')) {
        let title = rawLabel;
        if (id.startsWith('stash_trunk_') && !lowLabel.includes('targa')) {
            const plate = String(sec.id).slice(12).toUpperCase();
            if (plate) title = `Bagagliaio Auto • Targa ${plate}`;
        }
        return {
            icon: '🚗',
            eyebrow: isPersistent ? 'VEICOLO DI PROPRIETÀ' : 'VEICOLO ISPEZIONATO',
            title: title.toUpperCase(),
            theme: 'vehicle'
        };
    }

    if (id.startsWith('stash_glovebox_') || lowLabel.includes('portaoggetti')) {
        let title = rawLabel;
        if (id.startsWith('stash_glovebox_') && !lowLabel.includes('targa')) {
            const plate = String(sec.id).slice(15).toUpperCase();
            if (plate) title = `Portaoggetti Auto • Targa ${plate}`;
        }
        return {
            icon: '🚘',
            eyebrow: 'ABITACOLO VEICOLO',
            title: title.toUpperCase(),
            theme: 'vehicle'
        };
    }

    if (lowLabel.includes('carcassa')) {
        return {
            icon: '🚙',
            eyebrow: 'RELITTO VEICOLO',
            title: rawLabel.toUpperCase(),
            theme: 'scavenge'
        };
    }

    if (id.startsWith('stash_bag_') || (isPersistent && (lowLabel.startsWith('zaino') || lowLabel.includes('borsone')))) {
        const cleanTitle = lowLabel.startsWith('zaino:') ? rawLabel : `Zaino: ${rawLabel}`;
        return {
            icon: '🎒',
            eyebrow: 'SCOMPARTO ZAINO APERTO',
            title: cleanTitle.toUpperCase(),
            theme: 'backpack'
        };
    }

    if (lowLabel.includes('zombie') || lowLabel.includes('infetto') || lowLabel.includes('paziente zero')) {
        return {
            icon: '☣️',
            eyebrow: 'PERQUISIZIONE ZOMBIE',
            title: rawLabel.toUpperCase(),
            theme: 'zombie'
        };
    }

    if (lowLabel.includes('compagno') || lowLabel.startsWith('equipaggiamento di')) {
        return {
            icon: '🛡️',
            eyebrow: 'EQUIPAGGIAMENTO ALLEATO',
            title: rawLabel.toUpperCase(),
            theme: 'stash'
        };
    }

    if (lowLabel.includes('cadavere') || lowLabel.includes('predone') || lowLabel.includes('sopravvissuto caduto') || lowLabel.includes('assalitori')) {
        return {
            icon: '💀',
            eyebrow: 'PERQUISIZIONE CADAVERE',
            title: rawLabel.toUpperCase(),
            theme: 'corpse'
        };
    }

    if (lowLabel.includes('cassonetto') || lowLabel.includes('rifiuti')) {
        return {
            icon: '🗑️',
            eyebrow: 'ISPEZIONE RIFIUTI',
            title: rawLabel.toUpperCase(),
            theme: 'scavenge'
        };
    }

    if (isPersistent) {
        return {
            icon: '🗄️',
            eyebrow: 'DEPOSITO / CONTENITORE',
            title: rawLabel.toUpperCase(),
            theme: 'stash'
        };
    }

    if (id.startsWith('loot_') || lowLabel.includes('cassa') || lowLabel.includes('scorte') || lowLabel.includes('riforniment')) {
        return {
            icon: '📦',
            eyebrow: 'CONTENITORE / SCORTE APERTE',
            title: rawLabel.toUpperCase(),
            theme: 'crate'
        };
    }

    if (hasAnyItem || !lowLabel.includes('trascina qui')) {
        return {
            icon: '📦',
            eyebrow: 'OGGETTI SUL SUOLO',
            title: rawLabel.toUpperCase(),
            theme: 'crate'
        };
    }

    return {
        icon: '🫳',
        eyebrow: 'NESSUN CONTENITORE APERTO',
        title: 'A TERRA (TRASCINA QUI PER GETTARE)',
        theme: 'ground'
    };
}
function createSlotElement(containerId, slotId, item, options = {}) {
    const el = document.createElement('div');
    el.className = 'inv-slot';
    el.dataset.container = containerId;
    el.dataset.slot = String(slotId);

    if (options.isHotbar) {
        el.classList.add('is-hotbar-slot');
        const hk = document.createElement('span');
        hk.className = 'slot-hotkey';
        hk.textContent = slotId;
        el.appendChild(hk);
    }

    if (containerId !== 'equipment' && isAnyInventoryFilterActive()) {
        const matched = doesItemMatchFilter(item);
        el.classList.toggle('slot-filter-match', matched === true);
        el.classList.toggle('slot-filter-dimmed', matched !== true);
    }

    if (item) {
        el.classList.add('slot-occupied');
        el.dataset.itemCat = String(item.category || (item.weapon ? 'weapon' : 'misc'));
        if (containerId === 'equipment') {
            el.classList.add('slot-equipped');
        }
        const lockedSlot = isItemSlotLocked(item);
        if (lockedSlot) {
            el.classList.add('slot-is-locked');
            const lockBadge = document.createElement('span');
            lockBadge.className = 'slot-lock-badge';
            lockBadge.textContent = '🔒';
            lockBadge.title = 'Oggetto bloccato nei preferiti • Clicca o premi ALT+Click per sbloccare';
            lockBadge.addEventListener('mousedown', (ev) => {
                if (ev.button !== 0) return;
                ev.preventDefault();
                ev.stopPropagation();
                toggleSlotFavoriteLock(containerId, slotId, item);
            });
            el.appendChild(lockBadge);
        }
        const cnt = document.createElement('span');
        cnt.className = 'slot-count';
        cnt.textContent = item.customBadge
            ? item.customBadge
            : ((item.count || 1) > 1 ? `x${item.count}` : `${formatKg(item.weight)}kg`);
        el.appendChild(cnt);

        el.appendChild(createItemIconElement(item, 'slot-icon'));

        const lbl = document.createElement('div');
        lbl.className = 'slot-label';
        lbl.textContent = item.label || item.name;
        el.appendChild(lbl);

        const dur = item.metadata && item.metadata.durability !== undefined ? item.metadata.durability : 100;
        const durWrap = document.createElement('div');
        durWrap.className = 'slot-durability';
        const durBar = document.createElement('div');
        durBar.style.width = `${Math.max(0, Math.min(100, dur))}%`;
        durBar.style.background = durabilityColor(dur);
        durWrap.appendChild(durBar);
        el.appendChild(durWrap);

        if (item.weapon && item.metadata && item.metadata.attachments) {
            const modCount = Object.keys(item.metadata.attachments).filter((k) => !!item.metadata.attachments[k]).length;
            if (modCount > 0) {
                const modBadge = document.createElement('span');
                modBadge.className = 'slot-mods-badge';
                modBadge.textContent = `🔧${modCount}`;
                el.appendChild(modBadge);
            }
        }

        el.addEventListener('mouseenter', () => showInspector(item, containerId, slotId));

        el.addEventListener('mousedown', (e) => {
            if (e.button !== 0) return;
            e.preventDefault();

            if (item.isVirtualKeyring) {
                toggleKeyringDrawer();
                return;
            }

            if (e.altKey && canContainerLockSlots(containerId)) {
                toggleSlotFavoriteLock(containerId, slotId, item);
                return;
            }

            if (e.shiftKey) {
                quickTransferShiftClick(containerId, slotId, item);
                return;
            }

            drag.pending = true;
            drag.active = false;
            drag.ctrlSplit = !!e.ctrlKey;
            drag.startX = e.clientX;
            drag.startY = e.clientY;
            drag.sourceContainer = containerId;
            drag.sourceSlot = containerId === 'equipment' ? String(slotId) : Number(slotId);
            drag.item = item;
            drag.originEl = el;
        });

        el.addEventListener('contextmenu', (e) => {
            openSlotContextMenu(e, containerId, slotId, item);
        });

        if (!item.isVirtualKeyring && (containerId === 'player' || containerId === 'equipment')) {
            el.addEventListener('dblclick', () => {
                const payloadSlot = containerId === 'equipment' ? String(slotId) : Number(slotId);
                postNUI('useItem', { slot: payloadSlot, name: item.name });
            });
        }
    } else if (options.equipMeta) {
        const phIcon = document.createElement('div');
        phIcon.className = 'slot-placeholder-icon';
        phIcon.textContent = options.equipMeta.icon;
        el.appendChild(phIcon);

        const phName = document.createElement('div');
        phName.className = 'slot-placeholder-name';
        phName.textContent = options.equipMeta.label;
        el.appendChild(phName);

        if (containerId === 'equipment' && slotId === 'keys') {
            el.addEventListener('click', () => toggleKeyringDrawer());
            el.addEventListener('contextmenu', (e) => {
                e.preventDefault();
                toggleKeyringDrawer();
            });
        }
    }

    return el;
}

const DEFAULT_CLIENT_CURRENCIES = {
    cash: { key: 'cash', label: 'Contanti', icon: '💵', prefix: '$', suffix: '', tokenItem: '__currency_cash', showBadge: 'always', allowGive: true, allowDrop: true, allowStash: true, allowTrade: true },
    dirty_money: { key: 'dirty_money', label: 'Soldi Sporchi', icon: '🩸', prefix: '$', suffix: '', tokenItem: '__currency_dirty', showBadge: 'always', allowGive: true, allowDrop: true, allowStash: true, allowTrade: true },
    scrap: { key: 'scrap', label: 'Rottami', icon: '🔩', prefix: '', suffix: ' Rottami', tokenItem: '__currency_scrap', showBadge: 'always', allowGive: true, allowDrop: true, allowStash: true, allowTrade: true }
};

function getClientCurrencyDef(accKey) {
    const meta = state.player && state.player.currenciesMeta;
    if (meta && meta.defs && meta.defs[accKey]) {
        return meta.defs[accKey];
    }
    return DEFAULT_CLIENT_CURRENCIES[accKey] || null;
}

function getOrderedClientCurrencyKeys() {
    const meta = state.player && state.player.currenciesMeta;
    if (meta && meta.enabled === false) return [];
    if (meta && Array.isArray(meta.order) && meta.order.length > 0) {
        return meta.order;
    }
    return ['cash', 'dirty_money', 'scrap'];
}

function getPlayerCurrencyBalance(accKey) {
    const accs = (state.player && state.player.accounts) || {};
    return Math.max(0, Math.floor(Number(accs[accKey]) || 0));
}

function formatClientCurrency(accKey, amount) {
    const cDef = getClientCurrencyDef(accKey);
    const val = Math.max(0, Math.floor(Number(amount) || 0));
    if (!cDef) return String(val);
    return `${cDef.prefix || ''}${val}${cDef.suffix || ''}`;
}

function getExternalDepositableStash() {
    const sec = state.secondary;
    if (!sec || !sec.id) return null;
    const sid = String(sec.id);
    if (!sid.startsWith('stash_')) return null;
    if (sid.startsWith('stash_keys_') || sid.startsWith('stash_ammo_') || sid.startsWith('stash_bag_')) return null;
    return sec;
}

function openCurrencyBadgeMenu(e, accKey) {
    e.preventDefault();
    e.stopPropagation();
    closeHudThemePopover();

    const cDef = getClientCurrencyDef(accKey);
    if (!cDef) return;
    const bal = getPlayerCurrencyBalance(accKey);
    const menu = document.getElementById('slot-context-menu');
    if (!menu) return;

    menu.innerHTML = '';
    const header = document.createElement('div');
    header.className = 'ctx-header';
    header.innerHTML = `
        <div class="ctx-header-icon"><span class="slot-icon">${cDef.icon || '💵'}</span></div>
        <div class="ctx-header-meta">
            <div class="ctx-header-title">${cDef.label} (${formatClientCurrency(accKey, bal)})</div>
            <div class="ctx-header-sub">Account Portafoglio • Banca sempre protetta</div>
        </div>
    `;
    menu.appendChild(header);

    const addBtn = (icon, label, sub, onClick, disabled = false) => {
        const btn = document.createElement('button');
        btn.type = 'button';
        btn.className = 'ctx-item-btn';
        if (disabled) {
            btn.style.opacity = '0.45';
            btn.style.cursor = 'not-allowed';
        }
        btn.innerHTML = `
            <div class="ctx-item-row">
                <span class="ctx-item-icon">${icon}</span>
                <span>${label}</span>
            </div>
            ${sub ? `<div class="ctx-item-sub">${sub}</div>` : ''}
        `;
        btn.addEventListener('click', (ev) => {
            ev.stopPropagation();
            if (disabled) return;
            closeSlotContextMenu();
            onClick();
        });
        menu.appendChild(btn);
    };

    const topQty = parseInt(document.getElementById('move-qty')?.value, 10);
    const initialAmt = (!isNaN(topQty) && topQty > 0) ? Math.min(bal, topQty) : bal;
    const virtualCurrItem = {
        name: cDef.tokenItem || `__currency_${accKey}`,
        label: cDef.label,
        icon: cDef.icon || '💵',
        count: Math.max(1, bal)
    };

    if (cDef.allowGive !== false) {
        addBtn(
            '🤝',
            'Dai a Giocatore Vicino',
            bal > 0 ? 'Consegna denaro mano-a-mano a un sopravvissuto vicino' : 'Saldo pari a zero',
            () => {
                openGiveOrTradeModal('give_currency', {
                    currencyKey: accKey,
                    currencyDef: cDef,
                    maxAmount: bal
                });
            },
            bal <= 0
        );
    }

    const extStash = getExternalDepositableStash();
    if (cDef.allowStash !== false && extStash) {
        const shortStash = String(extStash.label || 'Deposito').split('•')[0].trim();
        addBtn(
            '📦',
            `Deposita in ${shortStash}`,
            bal > 0 ? 'Riponi una mazzetta nel contenitore aperto a sinistra' : 'Saldo pari a zero',
            () => {
                openSplitModal({
                    fromContainer: 'player',
                    fromSlot: 1,
                    item: virtualCurrItem,
                    maxCount: bal,
                    initialQty: initialAmt,
                    customAction: {
                        buttonLabel: `📦 DEPOSITA IN ${shortStash.slice(0, 14).toUpperCase()}`,
                        availLabel: `Saldo disponibile: ${formatClientCurrency(accKey, bal)}`,
                        onConfirm: async (pickedQty) => {
                            const res = await postNUI('currencyAction', {
                                action: 'stash',
                                account: accKey,
                                amount: pickedQty,
                                targetContainer: extStash.id,
                                activeSecondaryId: state.secondary ? state.secondary.id : null,
                                activeInternalId: getPrimaryInternalStash()?.id || null,
                                activeInternalIds: getOpenInternalStashIds()
                            });
                            applyMoveResult(res);
                        }
                    }
                });
            },
            bal <= 0
        );
    }

    if (cDef.allowDrop !== false) {
        addBtn(
            '🫳',
            'Posa a Terra',
            bal > 0 ? 'Lascia una mazzetta raccoglibile ai tuoi piedi' : 'Saldo pari a zero',
            () => {
                openSplitModal({
                    fromContainer: 'player',
                    fromSlot: 1,
                    item: virtualCurrItem,
                    maxCount: bal,
                    initialQty: initialAmt,
                    customAction: {
                        buttonLabel: '🫳 POSA A TERRA',
                        availLabel: `Saldo disponibile: ${formatClientCurrency(accKey, bal)}`,
                        onConfirm: async (pickedQty) => {
                            const res = await postNUI('currencyAction', {
                                action: 'drop',
                                account: accKey,
                                amount: pickedQty,
                                activeSecondaryId: state.secondary ? state.secondary.id : null,
                                activeInternalId: getPrimaryInternalStash()?.id || null,
                                activeInternalIds: getOpenInternalStashIds()
                            });
                            applyMoveResult(res);
                        }
                    }
                });
            },
            bal <= 0
        );
    }

    menu.classList.remove('hidden');
    const badgeRect = e.currentTarget && e.currentTarget.getBoundingClientRect ? e.currentTarget.getBoundingClientRect() : null;
    const mw = menu.offsetWidth || 248;
    const mh = menu.offsetHeight || 190;
    const anchorX = badgeRect ? badgeRect.left : (e.clientX + 4);
    const anchorY = badgeRect ? (badgeRect.bottom + 6) : (e.clientY + 4);
    menu.style.left = `${Math.min(window.innerWidth - mw - 10, Math.max(10, anchorX))}px`;
    menu.style.top = `${Math.min(window.innerHeight - mh - 10, Math.max(10, anchorY))}px`;
}

function updateTopbarCurrencyBadges(p) {
    const cashVal = (p.accounts && p.accounts.cash) || 0;
    const dirtyVal = (p.accounts && p.accounts.dirty_money) || 0;
    const scrapVal = (p.accounts && p.accounts.scrap) || 0;

    const cashEl = document.getElementById('ui-cash');
    const dirtyEl = document.getElementById('ui-dirty');
    const scrapEl = document.getElementById('ui-scrap');
    if (cashEl) cashEl.textContent = cashVal;
    if (dirtyEl) dirtyEl.textContent = dirtyVal;
    if (scrapEl) scrapEl.textContent = scrapVal;

    const badgeMap = {
        cash: { wrap: document.getElementById('ui-cash-wrap'), val: cashVal },
        dirty_money: { wrap: document.getElementById('ui-dirty-wrap'), val: dirtyVal },
        scrap: { wrap: document.getElementById('ui-scrap-wrap'), val: scrapVal }
    };
    const meta = p.currenciesMeta;
    const uiFeat = p.uiFeatures || {};

    Object.keys(badgeMap).forEach((accKey) => {
        const entry = badgeMap[accKey];
        if (!entry.wrap) return;
        if (accKey === 'scrap' && uiFeat.showScrap === false) {
            entry.wrap.classList.add('hidden');
            return;
        }
        const cDef = (meta && meta.defs && meta.defs[accKey]) || DEFAULT_CLIENT_CURRENCIES[accKey];
        if (!cDef || (meta && meta.enabled === false) || cDef.showBadge === false) {
            if (accKey === 'dirty_money') {
                entry.wrap.classList.add('hidden');
            }
            return;
        }
        if (cDef.showBadge === 'when_positive') {
            entry.wrap.classList.toggle('hidden', (Number(entry.val) || 0) <= 0);
        } else {
            entry.wrap.classList.remove('hidden');
        }
    });
}

function renderInventoryModal() {
    const p = state.player;
    if (!p) return;

    document.getElementById('ui-player-name').textContent = p.name || 'Sopravvissuto';
    if (p.faction && p.faction.label) {
        document.getElementById('ui-faction-badge').textContent = p.faction.gradeLabel
            ? `${p.faction.label} • ${p.faction.gradeLabel}`
            : p.faction.label;
    } else {
        document.getElementById('ui-faction-badge').textContent = 'Nomade';
    }
    const uiFeat = p.uiFeatures || {};
    const brandTagEl = document.getElementById('ui-brand-tag');
    if (brandTagEl && uiFeat.brandTitle) {
        brandTagEl.textContent = uiFeat.brandTitle;
    }
    const skillsTabBtnEl = document.getElementById('tab-btn-skills');
    if (skillsTabBtnEl) {
        const hideSkills = uiFeat.showSkills === false;
        skillsTabBtnEl.classList.toggle('hidden', hideSkills);
        if (hideSkills && !document.getElementById('tab-skills').classList.contains('hidden')) {
            document.getElementById('tab-skills').classList.add('hidden');
            document.getElementById('tab-inventory').classList.remove('hidden');
        }
    }
    updateTopbarCurrencyBadges(p);

    const pPct = Math.min(100, ((p.weight || 0) / (p.maxWeight || 30000)) * 100);
    document.getElementById('player-weight-text').textContent = `${formatKg(p.weight)} / ${formatKg(p.maxWeight)} kg`;
    document.getElementById('player-weight-fill').style.width = `${pPct}%`;

    const hotbarGrid = document.getElementById('player-hotbar-grid');
    const backpackGrid = document.getElementById('player-backpack-grid');
    hotbarGrid.innerHTML = '';
    backpackGrid.innerHTML = '';

    const inv = p.inventory || {};
    const maxSlots = p.maxSlots || 35;
    for (let s = 1; s <= maxSlots; s++) {
        const item = inv[String(s)] || inv[s] || null;
        if (s <= 5) {
            hotbarGrid.appendChild(createSlotElement('player', s, item, { isHotbar: true }));
        } else {
            backpackGrid.appendChild(createSlotElement('player', s, item));
        }
    }

    const sec = state.secondary || {
        id: 'drop_temp',
        label: 'A Terra (Trascina qui per gettare)',
        maxSlots: 24,
        maxWeight: 60000,
        weight: 0,
        items: {}
    };

    const secGrid = document.getElementById('secondary-grid');
    secGrid.innerHTML = '';
    const secItems = sec.items || {};
    const secMaxSlots = Math.max(4, Math.min(80, sec.maxSlots || 24));
    let hasAnySecItem = false;
    for (let s = 1; s <= secMaxSlots; s++) {
        const item = secItems[String(s)] || secItems[s] || null;
        if (item) hasAnySecItem = true;
        secGrid.appendChild(createSlotElement(sec.id, s, item));
    }

    const bannerMeta = resolveSecondaryBannerMeta(sec, hasAnySecItem);
    const secCardEl = document.getElementById('secondary-column-card');
    const secBannerEl = document.getElementById('secondary-context-banner');
    const secIconEl = document.getElementById('secondary-type-icon');
    const secEyebrowEl = document.getElementById('secondary-eyebrow');
    const secSlotsTextEl = document.getElementById('secondary-slots-text');

    if (secCardEl) secCardEl.dataset.secTheme = bannerMeta.theme;
    if (secBannerEl) secBannerEl.dataset.secTheme = bannerMeta.theme;
    if (secIconEl) secIconEl.textContent = bannerMeta.icon;
    if (secEyebrowEl) secEyebrowEl.textContent = bannerMeta.eyebrow;
    document.getElementById('secondary-title').textContent = bannerMeta.title;
    if (secSlotsTextEl) secSlotsTextEl.textContent = `${secMaxSlots} Slot`;

    const isPersistentStash = sec.id && String(sec.id).startsWith('stash_');
    const persistBadge = document.getElementById('stash-persist-badge');
    if (persistBadge) {
        persistBadge.classList.toggle('hidden', !isPersistentStash);
    }

    const sPct = Math.min(100, ((sec.weight || 0) / (sec.maxWeight || 60000)) * 100);
    document.getElementById('secondary-weight-text').textContent = `${formatKg(sec.weight)} / ${formatKg(sec.maxWeight)} kg`;
    document.getElementById('secondary-weight-fill').style.width = `${sPct}%`;

    const takeAllBtn = document.getElementById('btn-take-all');
    if (takeAllBtn) {
        takeAllBtn.classList.toggle('hidden', !hasAnySecItem);
    }

    const sortSecBtn = document.getElementById('btn-sort-secondary');
    if (sortSecBtn) {
        sortSecBtn.classList.toggle('hidden', !(isPersistentStash && hasAnySecItem));
    }

    syncQoLToolbarControls();
    renderFloatingStashes(sec.id);

    const equip = p.equipment || {};
    const krInfo = p.keyring || { count: 0, maxSlots: 10 };
    const krCount = Number(krInfo.count) || 0;
    const krMax = Number(krInfo.maxSlots) || 10;
    let equippedCount = 0;

    Object.keys(EQUIP_SLOT_META).forEach((slotKey) => {
        let wornItem = equip[slotKey] || null;

        if (slotKey === 'keys' && !wornItem && krCount > 0) {
            wornItem = {
                name: 'vehicle_key',
                label: 'Portachiavi Auto',
                icon: '🔑',
                count: krCount,
                weight: 0,
                customBadge: `${krCount}/${krMax}`,
                isVirtualKeyring: true,
                metadata: { durability: 100 },
                description: `Contiene ${krCount} ${InventoryLanguage.text("su")} ${krMax} chiavi veicolo salvate. Clicca per aprirlo e spostare le chiavi anche direttamente nelle casse esterne.`
            };
        }

        if (wornItem) equippedCount++;

        const wrap = document.getElementById(`eq-slot-wrap-${slotKey}`);
        if (wrap) {
            wrap.innerHTML = '';
            wrap.appendChild(createSlotElement('equipment', slotKey, wornItem, {
                equipMeta: EQUIP_SLOT_META[slotKey]
            }));
        }
    });

    const equipBadge = document.getElementById('equip-count-badge');
    if (equipBadge) {
        equipBadge.textContent = `🛡️ ${equippedCount} / ${Object.keys(EQUIP_SLOT_META).length} Indossati`;
    }

    const wornBagBtn = document.getElementById('btn-open-worn-bag');
    if (wornBagBtn) {
        const hasWornBag = !!(equip.back && (equip.back.hasBagStash || String(equip.back.name || '').startsWith('backpack_')));
        wornBagBtn.classList.toggle('hidden', !hasWornBag);
        const wornBagId = equip.back && equip.back.metadata && equip.back.metadata.bagStashId;
        const bagIsOpen = wornBagId ? !!state.internalStashes[wornBagId] : !!findOpenStashByKind('bag');
        wornBagBtn.textContent = bagIsOpen ? '📂 CHIUDI ZAINO' : '📂 APRI ZAINO';
    }

    const keyringBtn = document.getElementById('btn-open-keyring');
    if (keyringBtn) {
        const keysIsOpen = !!findOpenStashByKind('keys');
        keyringBtn.textContent = keysIsOpen
            ? '🔑 CHIUDI CHIAVI'
            : (krCount > 0 ? `🔑 CHIAVI (${krCount}/${krMax})` : '🔑 APRI CHIAVI');
    }

    const ammoPouchBtn = document.getElementById('btn-open-ammo-pouch');
    if (ammoPouchBtn) {
        const hasWornAmmo = !!(equip.ammo && (equip.ammo.hasAmmoStash || String(equip.ammo.name || '').startsWith('ammo_pouch_')));
        ammoPouchBtn.classList.toggle('hidden', !hasWornAmmo);
        const wornAmmoId = equip.ammo && equip.ammo.metadata && equip.ammo.metadata.ammoStashId;
        const ammoIsOpen = wornAmmoId ? !!state.internalStashes[wornAmmoId] : !!findOpenStashByKind('ammo');
        ammoPouchBtn.textContent = ammoIsOpen ? '🧨 CHIUDI GIBERNA' : '🧨 APRI GIBERNA';
    }

    renderSkillsTab();
}

function renderFloatingStashes(activeSecondaryId) {
    const layer = document.getElementById('floating-stashes-layer');
    if (!layer) return;

    const openIds = getOpenInternalStashIds().filter((id) => id !== activeSecondaryId);
    const openSet = new Set(openIds);

    layer.querySelectorAll('.floating-stash-win').forEach((existingEl) => {
        const sid = existingEl.dataset.stashId;
        if (!sid || !openSet.has(sid)) {
            existingEl.remove();
        }
    });

    if (openIds.length === 0) return;

    const topId = openIds[openIds.length - 1];
    const hasExt = hasRealExternalContainer();

    openIds.forEach((stashId, idx) => {
        const intSt = state.internalStashes[stashId];
        if (!intSt) return;

        const isKeys = intSt.kind === 'keys' || String(intSt.id).startsWith('stash_keys_');
        const isAmmo = intSt.kind === 'ammo' || String(intSt.id).startsWith('stash_ammo_');
        const kind = isKeys ? 'keys' : (isAmmo ? 'ammo' : 'bag');
        const isMin = !!state.minimizedStashes[stashId];
        const posKey = resolveFloatingPosKey(intSt);
        const kindKey = resolveDefaultKindFallbackKey(intSt);

        const intItems = intSt.items || {};
        const intMaxSlots = Math.max(4, Math.min(30, intSt.maxSlots || (isKeys ? 10 : (isAmmo ? 6 : 12))));
        let usedSlots = 0;
        for (let s = 1; s <= intMaxSlots; s++) {
            if (intItems[String(s)] || intItems[s]) usedSlots++;
        }

        const iconTxt = isKeys ? '🔑' : (isAmmo ? '🧨' : '🎒');
        const eyebrowTxt = isKeys
            ? 'PORTACHIAVI PERSISTENTE'
            : (isAmmo ? 'GIBERNA • SOLO MUNIZIONI' : 'ZAINO EQUIPAGGIATO');
        const titleTxt = String(intSt.label || 'Stash Interno').toUpperCase();
        const weightTxt = isKeys
            ? `${usedSlots}/${intMaxSlots} Chiavi`
            : `${formatKg(intSt.weight)}/${formatKg(intSt.maxWeight)} kg`;

        let winEl = layer.querySelector(`.floating-stash-win[data-stash-id="${CSS.escape(stashId)}"]`);

        if (!winEl) {
            const pos = getLockedFloatingPosition(intSt);
            winEl = document.createElement('div');
            winEl.className = 'floating-stash-win';
            winEl.dataset.stashId = stashId;
            winEl.dataset.intKind = kind;
            winEl.style.left = `${pos.x}px`;
            winEl.style.top = `${pos.y}px`;

            winEl.addEventListener('mousedown', (e) => {
                if (e.target.closest('.inv-slot')) return;
                focusFloatingStashDOMOnly(stashId);
            });

            const titleBar = document.createElement('div');
            titleBar.className = 'floating-win-titlebar';
            titleBar.title = 'Trascina per spostare • Doppio click per ridurre a barra';
            titleBar.innerHTML = `
                <div class="floating-title-left">
                    <span class="floating-drag-grip">⠿</span>
                    <span class="internal-stash-icon">${iconTxt}</span>
                    <div class="floating-title-headings">
                        <div class="internal-stash-eyebrow">${eyebrowTxt}</div>
                        <h3 class="floating-win-h3">${titleTxt}</h3>
                    </div>
                </div>
                <div class="internal-stash-actions">
                    <span class="internal-weight-pill">${weightTxt}</span>
                    <button type="button" class="internal-target-btn hidden" title="Scegli dove inviare gli oggetti premendo SHIFT + Click da questa finestra"></button>
                    <button type="button" class="internal-win-btn sort-win-btn" title="Ordina e compatta questo scomparto (preserva slot bloccati 🔒)">⇅</button>
                    <button type="button" class="internal-win-btn reset-pos-btn" title="Riallinea finestra nella colonna destra">↺</button>
                    <button type="button" class="internal-win-btn min-btn" title="Riduci/Espandi finestra">—</button>
                    <button type="button" class="internal-win-btn close-btn" title="Chiudi finestra">✕</button>
                </div>
            `;

            titleBar.addEventListener('mousedown', (e) => {
                if (e.button !== 0 || e.target.closest('button')) return;
                e.preventDefault();
                focusFloatingStashDOMOnly(stashId);
                const rect = winEl.getBoundingClientRect();
                floatingWinDrag.active = true;
                floatingWinDrag.stashId = stashId;
                floatingWinDrag.posKey = posKey;
                floatingWinDrag.kindKey = kindKey;
                floatingWinDrag.winEl = winEl;
                floatingWinDrag.offsetX = e.clientX - rect.left;
                floatingWinDrag.offsetY = e.clientY - rect.top;
            });

            titleBar.addEventListener('dblclick', (e) => {
                if (e.target.closest('button')) return;
                state.minimizedStashes[stashId] = !state.minimizedStashes[stashId];
                renderInventoryModal();
            });

            titleBar.querySelector('.internal-target-btn').addEventListener('click', (e) => {
                e.stopPropagation();
                state.internalShiftToExternal = !state.internalShiftToExternal;
                renderInventoryModal();
            });

            titleBar.querySelector('.sort-win-btn').addEventListener('click', (e) => {
                e.stopPropagation();
                triggerSortContainer(stashId);
            });

            titleBar.querySelector('.reset-pos-btn').addEventListener('click', (e) => {
                e.stopPropagation();
                delete state.sessionWinCoords[stashId];
                delete floatWinPositions[posKey];
                delete floatWinPositions[kindKey];
                saveFloatWinPositions();
                const cleanPos = avoidCollisionWithOpenWindows(stashId, computeCleanRightStackPosition(intSt));
                state.sessionWinCoords[stashId] = cleanPos;
                winEl.style.left = `${cleanPos.x}px`;
                winEl.style.top = `${cleanPos.y}px`;
            });

            titleBar.querySelector('.min-btn').addEventListener('click', (e) => {
                e.stopPropagation();
                state.minimizedStashes[stashId] = !state.minimizedStashes[stashId];
                renderInventoryModal();
            });

            titleBar.querySelector('.close-btn').addEventListener('click', (e) => {
                e.stopPropagation();
                closeInternalStashById(stashId);
                renderInventoryModal();
            });

            const bodyEl = document.createElement('div');
            bodyEl.className = 'floating-win-body';
            const gridEl = document.createElement('div');
            gridEl.className = 'slot-grid cols-5 internal-grid';
            gridEl.addEventListener('scroll', closeSlotContextMenu);
            bodyEl.appendChild(gridEl);

            winEl.appendChild(titleBar);
            winEl.appendChild(bodyEl);
            layer.appendChild(winEl);
        }

        winEl.dataset.intKind = kind;
        winEl.style.zIndex = String(265 + idx);
        winEl.classList.toggle('is-focused', stashId === topId);
        winEl.classList.toggle('is-minimized', isMin);

        const h3El = winEl.querySelector('.floating-win-h3');
        if (h3El) h3El.textContent = titleTxt;
        const pillEl = winEl.querySelector('.internal-weight-pill');
        if (pillEl) pillEl.textContent = weightTxt;

        const shiftBtn = winEl.querySelector('.internal-target-btn');
        if (shiftBtn) {
            shiftBtn.classList.toggle('hidden', !hasExt);
            if (hasExt) {
                shiftBtn.textContent = state.internalShiftToExternal ? 'Shift ➔ 📦 Cassa' : 'Shift ➔ 🎒 Zaino';
            }
        }

        const minBtn = winEl.querySelector('.min-btn');
        if (minBtn) {
            minBtn.textContent = isMin ? '▢' : '—';
            minBtn.title = isMin
                ? 'Espandi finestra'
                : 'Riduci a barra (puoi comunque trascinarci oggetti sopra!)';
        }

        const gridEl = winEl.querySelector('.internal-grid');
        if (gridEl) {
            const prevScroll = gridEl.scrollTop;
            gridEl.innerHTML = '';
            for (let s = 1; s <= intMaxSlots; s++) {
                const it = intItems[String(s)] || intItems[s] || null;
                gridEl.appendChild(createSlotElement(intSt.id, s, it));
            }
            if (prevScroll > 0) {
                gridEl.scrollTop = prevScroll;
            }
        }
    });
}

function renderSkillsTab() {
    const p = state.player;
    if (!p || !p.progression) return;

    const prog = p.progression;
    const req = p.xpRequired || 250;
    const pts = prog.points || 0;

    document.getElementById('rpg-level').textContent = prog.level || 1;
    document.getElementById('rpg-xp').textContent = prog.xp || 0;
    document.getElementById('rpg-xp-req').textContent = req;
    document.getElementById('rpg-xp-fill').style.width = `${Math.min(100, ((prog.xp || 0) / req) * 100)}%`;
    document.getElementById('rpg-points').textContent = pts;

    const dot = document.getElementById('skill-points-dot');
    if (pts > 0) {
        dot.textContent = pts;
        dot.classList.remove('hidden');
    } else {
        dot.classList.add('hidden');
    }

    const listEl = document.getElementById('skills-list');
    listEl.innerHTML = '';

    Object.values(state.skillsDef || {}).forEach((def) => {
        const cur = (prog.skills && prog.skills[def.id]) || 0;
        const max = def.maxLevel || 10;
        const card = document.createElement('div');
        card.className = 'skill-card';
        card.innerHTML = `
            <div class="skill-info">
                <h3>${def.icon || '⭐'} ${def.label} <span style="color:#fbbf24;">(Lv. ${cur}/${max})</span></h3>
                <p>${def.description}</p>
            </div>
        `;
        const btn = document.createElement('button');
        btn.className = 'skill-upgrade-btn';
        btn.disabled = pts <= 0 || cur >= max;
        btn.textContent = cur >= max ? 'MAX' : '+ POTENZIA';
        btn.addEventListener('click', async () => {
            const res = await postNUI('upgradeSkill', { skillId: def.id });
            if (res && res.ok && res.player) {
                state.player = res.player;
                renderInventoryModal();
            }
        });
        card.appendChild(btn);
        listEl.appendChild(card);
    });
}

const takeAllBtnEl = document.getElementById('btn-take-all');
if (takeAllBtnEl) {
    takeAllBtnEl.addEventListener('click', async () => {
        if (!state.secondary || !state.secondary.id) return;
        const res = await postNUI('takeAll', { containerId: state.secondary.id });
        if (res && res.ok) {
            if (res.player) state.player = res.player;
            if (res.secondary) state.secondary = res.secondary;
            renderInventoryModal();
            renderPersistentHotbar();
        }
    });
}

const openWornBagBtnEl = document.getElementById('btn-open-worn-bag');
if (openWornBagBtnEl) {
    openWornBagBtnEl.addEventListener('click', () => {
        openBagDrawer('equipment', 'back');
    });
}

const openKeyringBtnEl = document.getElementById('btn-open-keyring');
if (openKeyringBtnEl) {
    openKeyringBtnEl.addEventListener('click', () => {
        toggleKeyringDrawer();
    });
}

const openAmmoPouchBtnEl = document.getElementById('btn-open-ammo-pouch');
if (openAmmoPouchBtnEl) {
    openAmmoPouchBtnEl.addEventListener('click', () => {
        openAmmoPouchDrawer('equipment', 'ammo');
    });
}

const splitInputEl = document.getElementById('split-qty-input');
const splitSliderEl = document.getElementById('split-qty-slider');
if (splitInputEl) {
    splitInputEl.addEventListener('input', () => syncSplitQtyValue(splitInputEl.value));
}
if (splitSliderEl) {
    splitSliderEl.addEventListener('input', () => syncSplitQtyValue(splitSliderEl.value));
}
document.getElementById('btn-split-minus')?.addEventListener('click', () => {
    syncSplitQtyValue((Number(splitInputEl.value) || 1) - 1);
});
document.getElementById('btn-split-plus')?.addEventListener('click', () => {
    syncSplitQtyValue((Number(splitInputEl.value) || 1) + 1);
});
document.querySelectorAll('#split-qty-modal .split-preset-btn').forEach((btn) => {
    btn.addEventListener('click', () => {
        if (!splitModalCtx) return;
        const maxC = getSplitModalMaxCount(splitModalCtx);
        const p = btn.dataset.preset;
        if (p === '1') syncSplitQtyValue(1);
        else if (p === 'quarter') syncSplitQtyValue(Math.max(1, Math.round(maxC * 0.25)));
        else if (p === 'half') syncSplitQtyValue(Math.max(1, Math.round(maxC * 0.5)));
        else if (p === 'all') syncSplitQtyValue(maxC);
    });
});
document.getElementById('btn-split-transfer')?.addEventListener('click', () => executeSplitTransfer('transfer'));
document.getElementById('btn-split-divide')?.addEventListener('click', () => executeSplitTransfer('divide'));
document.getElementById('btn-split-cancel')?.addEventListener('click', closeSplitModal);
document.getElementById('split-qty-modal')?.addEventListener('mousedown', (e) => {
    if (e.target && e.target.id === 'split-qty-modal') {
        closeSplitModal();
    }
});

const studioDragZoneEl = document.getElementById('studio-3d-drag-zone');
if (studioDragZoneEl) {
    studioDragZoneEl.addEventListener('mousedown', (e) => {
        if (e.button !== 0 || !studioState.open) return;
        e.preventDefault();
        studioState.dragging = true;
        studioState.lastX = e.clientX;
        studioState.lastY = e.clientY;
    });
    studioDragZoneEl.addEventListener('wheel', (e) => {
        if (!studioState.open) return;
        e.preventDefault();
        postNUI('zoomInspect3D', { delta: e.deltaY });
    }, { passive: false });
}
document.getElementById('btn-studio-back')?.addEventListener('click', () => closeInspect3DOverlay(false));
document.getElementById('btn-studio-reset')?.addEventListener('click', () => postNUI('resetInspect3D'));

window.addEventListener('contextmenu', (e) => {
    if (!e.target.closest('.inv-slot') && !e.target.closest('#slot-context-menu') && !e.target.closest('.curr-interactive')) {
        e.preventDefault();
        closeSlotContextMenu();
    }
});

document.querySelectorAll('.curr-interactive[data-currency-account]').forEach((badgeBtn) => {
    const accKey = badgeBtn.dataset.currencyAccount;
    badgeBtn.addEventListener('click', (e) => openCurrencyBadgeMenu(e, accKey));
    badgeBtn.addEventListener('contextmenu', (e) => openCurrencyBadgeMenu(e, accKey));
});
document.getElementById('player-backpack-grid')?.addEventListener('scroll', closeSlotContextMenu);
document.getElementById('secondary-grid')?.addEventListener('scroll', closeSlotContextMenu);

document.querySelectorAll('.tab-btn').forEach((btn) => {
    btn.addEventListener('click', () => {
        document.querySelectorAll('.tab-btn').forEach((b) => b.classList.remove('active'));
        btn.classList.add('active');
        const target = btn.dataset.tab;
        document.getElementById('tab-inventory').classList.toggle('hidden', target !== 'inventory');
        document.getElementById('tab-skills').classList.toggle('hidden', target !== 'skills');
        document.getElementById('floating-stashes-layer')?.classList.toggle('hidden', target !== 'inventory');
        requestAnimationFrame(() => {
            applyAllMainPanelPositions();
            if (target === 'inventory') {
                syncStageViewportToLua();
            }
        });
    });
});

document.getElementById('btn-hud-theme')?.addEventListener('click', (e) => {
    e.preventDefault();
    e.stopPropagation();
    const pop = document.getElementById('hud-theme-popover');
    if (!pop) return;
    const willOpen = pop.classList.contains('hidden');
    pop.classList.toggle('hidden', !willOpen);
    document.getElementById('btn-hud-theme')?.classList.toggle('is-open', willOpen);
    if (willOpen) {
        focusMainPanelDOMOnly('topbar');
    }
});

document.querySelectorAll('#hud-theme-popover .theme-opt-btn').forEach((btn) => {
    btn.addEventListener('click', (e) => {
        e.preventDefault();
        e.stopPropagation();
        const picked = normalizeHudTheme(btn.dataset.hudTheme) || 'default';
        uiLayout.theme = picked;
        applyAllMainPanelPositions();
        requestAnimationFrame(syncStageViewportToLua);
        closeHudThemePopover();
        persistUILayout(true);
    });
});

document.getElementById('btn-layout-lock')?.addEventListener('click', () => {
    uiLayout.locked = !uiLayout.locked;
    persistUILayout(true);
});

document.getElementById('btn-layout-reset')?.addEventListener('click', () => {
    resetAllUILayoutPositions();
});

document.getElementById('inv-search-input')?.addEventListener('input', (e) => {
    state.searchQuery = e.target.value || '';
    applyLiveFilterClassesToDOM();
});

document.getElementById('btn-clear-search')?.addEventListener('click', () => {
    state.searchQuery = '';
    const inp = document.getElementById('inv-search-input');
    if (inp) {
        inp.value = '';
        inp.focus();
    }
    applyLiveFilterClassesToDOM();
});

document.querySelectorAll('#inv-category-pills .qol-cat-pill').forEach((btn) => {
    btn.addEventListener('click', () => {
        const picked = btn.dataset.cat || 'all';
        state.activeCategory = (picked !== 'all' && state.activeCategory === picked) ? 'all' : picked;
        applyLiveFilterClassesToDOM();
    });
});

document.getElementById('btn-sort-backpack')?.addEventListener('click', () => {
    triggerSortContainer('player');
});

document.getElementById('btn-sort-secondary')?.addEventListener('click', () => {
    if (state.secondary && state.secondary.id && String(state.secondary.id).startsWith('stash_')) {
        triggerSortContainer(state.secondary.id);
    }
});

window.addEventListener('resize', () => {
    const modal = document.getElementById('inventory-modal');
    if (modal && !modal.classList.contains('hidden')) {
        hydrateFloatPositionsFromLayout();
        applyAllMainPanelPositions();
    }
});

let isClosingInventoryModal = false;
window.addEventListener('keydown', (e) => {
    if (studioState.open) {
        if (e.key === 'Escape') {
            e.preventDefault();
            e.stopPropagation();
            closeInspect3DOverlay(false);
            return;
        }
        if (e.key === 'Tab') {
            e.preventDefault();
            e.stopPropagation();
            if (e.repeat || isClosingInventoryModal) return;
            isClosingInventoryModal = true;
            closeInspect3DOverlay(false);
            closeSlotContextMenu();
            closeSplitModal();
            cleanupDragState();
            state.pendingSyncRender = false;
            postNUI('closeInventory');
            return;
        }
        return;
    }

    if (isSplitModalOpen()) {
        if (e.key === 'Escape') {
            e.preventDefault();
            e.stopPropagation();
            closeSplitModal();
            return;
        }
        if (e.key === 'Enter') {
            e.preventDefault();
            e.stopPropagation();
            const transferHidden = document.getElementById('btn-split-transfer')?.classList.contains('hidden');
            executeSplitTransfer(transferHidden ? 'divide' : 'transfer');
            return;
        }
        if (e.key !== 'Tab') return;
    }

    if (e.key === 'Escape') {
        const themePop = document.getElementById('hud-theme-popover');
        if (themePop && !themePop.classList.contains('hidden')) {
            e.preventDefault();
            e.stopPropagation();
            closeHudThemePopover();
            return;
        }
        const ctxMenu = document.getElementById('slot-context-menu');
        if (ctxMenu && !ctxMenu.classList.contains('hidden')) {
            e.preventDefault();
            e.stopPropagation();
            closeSlotContextMenu();
            return;
        }
        if (isGiveModalOpen()) {
            e.preventDefault();
            e.stopPropagation();
            closeGiveModal();
            return;
        }
        if (tradeState.open) {
            e.preventDefault();
            e.stopPropagation();
            postNUI('cancelTrade');
            return;
        }
        const searchInp = document.getElementById('inv-search-input');
        if ((searchInp && document.activeElement === searchInp) || isAnyInventoryFilterActive()) {
            e.preventDefault();
            e.stopPropagation();
            state.searchQuery = '';
            state.activeCategory = 'all';
            if (searchInp) searchInp.blur();
            applyLiveFilterClassesToDOM();
            return;
        }
    }

    if (e.key === 'Escape' || e.key === 'Tab') {
        const modal = document.getElementById('inventory-modal');
        if (!modal.classList.contains('hidden')) {
            e.preventDefault();
            e.stopPropagation();
            if (e.repeat || isClosingInventoryModal) return;
            isClosingInventoryModal = true;
            closeSplitModal();
            cleanupDragState();
            state.pendingSyncRender = false;
            postNUI('closeInventory');
        }
    }
});

let hotbarFlashTimer = null;
function flashHotbar(activeSlot) {
    state.activeHotbarFlashSlot = activeSlot;
    renderPersistentHotbar();
    clearTimeout(hotbarFlashTimer);
    hotbarFlashTimer = setTimeout(() => {
        state.activeHotbarFlashSlot = null;
        renderPersistentHotbar();
    }, 900);
}

window.addEventListener('message', (event) => {
    const data = event.data;
    if (!data || !data.action) return;

    if (data.action === 'openInventory') {
        isClosingInventoryModal = false;
        state.pinnedInspector = null;
        state.searchQuery = '';
        state.activeCategory = 'all';
        clearAllOpenInternalStashes();
        state.internalShiftToExternal = true;
        closeInspect3DOverlay(true);
        closeSlotContextMenu();
        closeHudThemePopover();
        closeSplitModal();
        closeGiveModal();
        cleanupDragState();
        state.pendingSyncRender = false;
        state.player = data.player;
        state.secondary = data.secondary;
        state.skillsDef = data.skillsDef || state.skillsDef;

        if (data.defaultTheme) {
            serverDefaultHudTheme = normalizeHudTheme(data.defaultTheme) || serverDefaultHudTheme;
        }
        if (data.uiLayout) {
            ingestIncomingUILayout(data.uiLayout);
        } else if (data.player && data.player.uiLayout) {
            ingestIncomingUILayout(data.player.uiLayout);
        } else {
            updateLayoutControlButtonsUI();
        }
        closeHudThemePopover();

        const modal = document.getElementById('inventory-modal');
        modal.classList.remove('hidden');
        document.querySelectorAll('.tab-btn').forEach((b) => b.classList.toggle('active', b.dataset.tab === 'inventory'));
        document.getElementById('tab-inventory').classList.remove('hidden');
        document.getElementById('tab-skills').classList.add('hidden');
        document.getElementById('floating-stashes-layer')?.classList.remove('hidden');

        renderInventoryModal();
        applyAllMainPanelPositions();
        renderPersistentHotbar();
        requestAnimationFrame(syncStageViewportToLua);
    } else if (data.action === 'closeInventory') {
        setPreviewReady(false);
        isClosingInventoryModal = false;
        mainPanelDrag.active = false;
        mainPanelDrag.moved = false;
        if (mainPanelDrag.panelEl) mainPanelDrag.panelEl.classList.remove('panel-is-dragging');
        mainPanelDrag.panelEl = null;
        clearAllOpenInternalStashes();
        closeInspect3DOverlay(true);
        closeSlotContextMenu();
        closeHudThemePopover();
        closeSplitModal();
        closeGiveModal();
        cleanupDragState();
        state.pendingSyncRender = false;
        document.getElementById('inventory-modal').classList.add('hidden');
        renderPersistentHotbar();
    } else if (data.action === 'syncPlayerData') {
        state.player = data.player;
        if (data.defaultTheme) {
            serverDefaultHudTheme = normalizeHudTheme(data.defaultTheme) || serverDefaultHudTheme;
        }
        if (data.uiLayout) {
            ingestIncomingUILayout(data.uiLayout);
        } else if (data.player && data.player.uiLayout) {
            ingestIncomingUILayout(data.player.uiLayout);
        } else {
            applyActiveHudThemeToDOM();
        }
        if (studioState.open) {
            refreshStudioItemFromState(null);
        }
        if (!document.getElementById('inventory-modal').classList.contains('hidden')) {
            if (drag.pending || drag.active || floatingWinDrag.active || mainPanelDrag.active) {
                state.pendingSyncRender = true;
            } else {
                state.pendingSyncRender = false;
                renderInventoryModal();
            }
        }
        renderPersistentHotbar();
    } else if (data.action === 'setHotbarVisible') {
        state.hudVisible = !!data.visible;
        renderPersistentHotbar();
    } else if (data.action === 'flashHotbar') {
        flashHotbar(data.slot);
    } else if (data.action === 'tradeOpened') {
        closeSlotContextMenu();
        closeSplitModal();
        closeGiveModal();
        tradeState.open = true;
        tradeState.data = data.trade || null;
        if (data.trade && data.trade.player) {
            state.player = data.trade.player;
        }
        document.getElementById('trade-overlay')?.classList.remove('hidden');
        renderTradeOverlay();
    } else if (data.action === 'tradeUpdated') {
        if (data.trade) {
            tradeState.open = true;
            tradeState.data = data.trade;
            if (data.trade.player) {
                state.player = data.trade.player;
            }
            renderTradeOverlay();
            if (!document.getElementById('inventory-modal').classList.contains('hidden')) {
                renderInventoryModal();
            }
        }
    } else if (data.action === 'tradeClosed') {
        closeSplitModal();
        tradeState.open = false;
        tradeState.data = null;
        document.getElementById('trade-overlay')?.classList.add('hidden');
        if (data.player) {
            state.player = data.player;
        }
        if (!document.getElementById('inventory-modal').classList.contains('hidden')) {
            renderInventoryModal();
        }
        renderPersistentHotbar();
    }
});

let giveModalCtx = null;
let tradeState = {
    open: false,
    data: null
};

function isGiveModalOpen() {
    const el = document.getElementById('give-player-modal');
    return !!(el && !el.classList.contains('hidden'));
}

function closeGiveModal() {
    giveModalCtx = null;
    document.getElementById('give-player-modal')?.classList.add('hidden');
    postNUI('highlightNearbyPlayer', { targetId: null });
}

function syncGiveQtyValue(rawVal) {
    if (!giveModalCtx) return 1;
    let maxC = 1;
    if (giveModalCtx.mode === 'give_currency') {
        maxC = Math.max(1, Number(giveModalCtx.maxAmount) || 1);
    } else if (giveModalCtx.mode === 'give' && giveModalCtx.item) {
        const isEq = giveModalCtx.fromContainer === 'equipment';
        maxC = isEq ? 1 : Math.max(1, Number(giveModalCtx.item.count) || 1);
    } else {
        return 1;
    }
    const clamped = Math.max(1, Math.min(maxC, Math.floor(Number(rawVal) || 1)));
    const inp = document.getElementById('give-qty-input');
    if (inp) inp.value = String(clamped);
    return clamped;
}

function renderGivePlayersList() {
    const listEl = document.getElementById('give-players-list');
    const confirmBtn = document.getElementById('btn-give-confirm');
    if (!listEl || !giveModalCtx) return;

    listEl.innerHTML = '';
    const players = giveModalCtx.players || [];

    if (players.length === 0) {
        listEl.innerHTML = `
            <div class="give-empty-hint">
                Nessun giocatore rilevato entro <strong>3.5m</strong>.<br/>
                Avvicinati a un sopravvissuto (o se sei Admin digita <strong>/tradetest</strong> per evocare il Bot di prova!).
            </div>
        `;
        if (confirmBtn) confirmBtn.disabled = true;
        postNUI('highlightNearbyPlayer', { targetId: null });
        return;
    }

    if (!players.some((p) => p.id === giveModalCtx.selectedId)) {
        giveModalCtx.selectedId = players[0].id;
    }

    postNUI('highlightNearbyPlayer', { targetId: giveModalCtx.selectedId });

    players.forEach((pl) => {
        const row = document.createElement('div');
        row.className = 'give-player-row';
        if (pl.id === giveModalCtx.selectedId) row.classList.add('selected');
        const leadIcon = pl.isTestBot ? '' : (pl.isMasked ? '🤿 ' : '👤 ');
        row.innerHTML = `
            <span data-no-i18n>${leadIcon}${pl.name}</span>
            <span class="give-player-meta-right">
                ${pl.dir ? `<span class="give-player-dir">${pl.dir}</span>` : ''}
                <span class="give-player-dist">${pl.dist}m</span>
            </span>
        `;
        row.addEventListener('mouseenter', () => {
            postNUI('highlightNearbyPlayer', { targetId: pl.id });
        });
        row.addEventListener('mouseleave', () => {
            if (giveModalCtx) {
                postNUI('highlightNearbyPlayer', { targetId: giveModalCtx.selectedId });
            }
        });
        row.addEventListener('click', () => {
            giveModalCtx.selectedId = pl.id;
            renderGivePlayersList();
        });
        listEl.appendChild(row);
    });

    if (confirmBtn) confirmBtn.disabled = (giveModalCtx.selectedId == null);
}

async function refreshGiveModalPlayers() {
    if (!giveModalCtx) return;
    const res = await postNUI('getNearbyPlayers');
    if (!giveModalCtx) return;
    giveModalCtx.players = (res && Array.isArray(res.players)) ? res.players : [];
    renderGivePlayersList();
}

async function openGiveOrTradeModal(mode, opts = {}) {
    closeSlotContextMenu();
    closeSplitModal();

    giveModalCtx = {
        mode,
        fromContainer: opts.fromContainer || 'player',
        fromSlot: opts.fromSlot,
        item: opts.item || null,
        currencyKey: opts.currencyKey || null,
        currencyDef: opts.currencyDef || null,
        maxAmount: Number(opts.maxAmount) || 0,
        players: [],
        selectedId: null
    };

    const iconWrap = document.getElementById('give-modal-icon');
    const eyebrowEl = document.getElementById('give-modal-eyebrow');
    const titleEl = document.getElementById('give-modal-title');
    const subEl = document.getElementById('give-modal-sub');
    const qtySec = document.getElementById('give-qty-section');
    const confirmBtn = document.getElementById('btn-give-confirm');

    if (mode === 'give_currency' && giveModalCtx.currencyDef) {
        const cDef = giveModalCtx.currencyDef;
        const maxC = Math.max(1, giveModalCtx.maxAmount);
        if (iconWrap) iconWrap.textContent = cDef.icon || '💵';
        if (eyebrowEl) eyebrowEl.textContent = 'PASSAGGIO VALUTA MANO-A-MANO';
        if (titleEl) titleEl.textContent = cDef.label;
        if (subEl) subEl.textContent = `Disponibili: ${formatClientCurrency(giveModalCtx.currencyKey, maxC)} • Scegli il destinatario`;
        if (qtySec) qtySec.classList.toggle('hidden', maxC <= 1);
        const topQty = parseInt(document.getElementById('move-qty')?.value, 10);
        syncGiveQtyValue((!isNaN(topQty) && topQty > 0) ? topQty : maxC);
        if (confirmBtn) confirmBtn.textContent = '🤝 CONSEGNA VALUTA';
    } else if (mode === 'give' && giveModalCtx.item) {
        const it = giveModalCtx.item;
        const isEq = giveModalCtx.fromContainer === 'equipment';
        const maxC = isEq ? 1 : Math.max(1, Number(it.count) || 1);
        if (iconWrap) {
            iconWrap.innerHTML = '';
            iconWrap.appendChild(createItemIconElement(it, 'slot-icon'));
        }
        if (eyebrowEl) eyebrowEl.textContent = 'PASSAGGIO DIRETTO MANO-A-MANO';
        if (titleEl) titleEl.textContent = it.label || it.name;
        if (subEl) subEl.textContent = `Disponibili: x${maxC} • Scegli a chi consegnarlo`;
        if (qtySec) qtySec.classList.toggle('hidden', maxC <= 1);
        const topQty = parseInt(document.getElementById('move-qty')?.value, 10);
        syncGiveQtyValue((!isNaN(topQty) && topQty > 0) ? topQty : maxC);
        if (confirmBtn) confirmBtn.textContent = '🤝 CONSEGNA';
    } else {
        if (iconWrap) iconWrap.textContent = '🔄';
        if (eyebrowEl) eyebrowEl.textContent = 'SCAMBIO SICURO BILATERALE';
        if (titleEl) titleEl.textContent = 'Scegli Partner di Scambio';
        if (subEl) subEl.textContent = 'Invia un invito di scambio anti-truffa a un giocatore vicino';
        if (qtySec) qtySec.classList.add('hidden');
        if (confirmBtn) confirmBtn.textContent = '🔄 INVIA RICHIESTA';
    }

    document.getElementById('give-player-modal')?.classList.remove('hidden');
    await refreshGiveModalPlayers();
}

document.getElementById('btn-open-trade')?.addEventListener('click', () => {
    openGiveOrTradeModal('trade');
});

document.getElementById('give-qty-input')?.addEventListener('input', (e) => syncGiveQtyValue(e.target.value));
document.getElementById('btn-give-minus')?.addEventListener('click', () => {
    syncGiveQtyValue((Number(document.getElementById('give-qty-input')?.value) || 1) - 1);
});
document.getElementById('btn-give-plus')?.addEventListener('click', () => {
    syncGiveQtyValue((Number(document.getElementById('give-qty-input')?.value) || 1) + 1);
});
document.querySelectorAll('.give-preset-btn').forEach((btn) => {
    btn.addEventListener('click', () => {
        if (!giveModalCtx) return;
        const maxC = giveModalCtx.mode === 'give_currency'
            ? Math.max(1, Number(giveModalCtx.maxAmount) || 1)
            : (giveModalCtx.item ? Math.max(1, Number(giveModalCtx.item.count) || 1) : 1);
        const p = btn.dataset.preset;
        if (p === '1') syncGiveQtyValue(1);
        else if (p === 'half') syncGiveQtyValue(Math.max(1, Math.round(maxC * 0.5)));
        else if (p === 'all') syncGiveQtyValue(maxC);
    });
});
document.getElementById('btn-give-refresh')?.addEventListener('click', refreshGiveModalPlayers);
document.getElementById('btn-give-cancel')?.addEventListener('click', closeGiveModal);
document.getElementById('give-player-modal')?.addEventListener('mousedown', (e) => {
    if (e.target && e.target.id === 'give-player-modal') closeGiveModal();
});

document.getElementById('btn-give-confirm')?.addEventListener('click', async () => {
    if (!giveModalCtx || giveModalCtx.selectedId == null) return;
    const ctx = giveModalCtx;
    const targetId = ctx.selectedId;

    if (ctx.mode === 'trade') {
        closeGiveModal();
        await postNUI('requestTrade', { targetId });
        return;
    }

    const qty = syncGiveQtyValue(document.getElementById('give-qty-input')?.value);
    closeGiveModal();

    if (ctx.mode === 'give_currency' && ctx.currencyKey) {
        const resCurr = await postNUI('currencyAction', {
            action: 'give',
            account: ctx.currencyKey,
            targetId,
            amount: qty,
            activeSecondaryId: state.secondary ? state.secondary.id : null,
            activeInternalId: getPrimaryInternalStash()?.id || null,
            activeInternalIds: getOpenInternalStashIds()
        });
        applyMoveResult(resCurr);
        return;
    }

    const res = await postNUI('giveItemToPlayer', {
        targetId,
        fromContainer: ctx.fromContainer,
        fromSlot: ctx.fromSlot,
        count: qty,
        activeSecondaryId: state.secondary ? state.secondary.id : null,
        activeInternalId: getPrimaryInternalStash()?.id || null,
        activeInternalIds: getOpenInternalStashIds()
    });
    applyMoveResult(res);
});

function showTradeItemInspector(item) {
    const box = document.getElementById('trade-inspector');
    if (!box || !item) return;
    const dur = item.metadata && item.metadata.durability !== undefined ? item.metadata.durability : 100;
    const totalKg = (((item.weight || 0) * (item.count || 1)) / 1000).toFixed(2);
    const plateTxt = item.metadata && item.metadata.plate ? ` • Targa: ${item.metadata.plate}` : '';
    const modsCount = (item.weapon && item.metadata && item.metadata.attachments)
        ? Object.keys(item.metadata.attachments).filter((k) => !!item.metadata.attachments[k]).length
        : 0;
    const modsTxt = modsCount > 0 ? ` • 🔧 ${modsCount} Accessori Montati` : '';

    box.innerHTML = `
        <div class="insp-title">
            <span>${item.label || item.name} (x${item.count || 1})</span>
            <span>${totalKg} kg • Integrità ${dur}%${plateTxt}${modsTxt}</span>
        </div>
        <div class="insp-desc">${item.description || 'Oggetto verificato sul tavolo di scambio.'}</div>
    `;
}

function createTradeDisplaySlot(item, opts = {}) {
    const el = document.createElement('div');
    el.className = 'inv-slot';
    if (!item) return el;
    el.classList.add('slot-occupied');
    el.dataset.itemCat = String(item.category || (item.weapon ? 'weapon' : 'misc'));

    const cnt = document.createElement('span');
    cnt.className = 'slot-count';
    cnt.textContent = (item.count || 1) > 1 ? `x${item.count}` : `${formatKg(item.weight)}kg`;
    el.appendChild(cnt);

    el.appendChild(createItemIconElement(item, 'slot-icon'));

    const lbl = document.createElement('div');
    lbl.className = 'slot-label';
    lbl.textContent = item.label || item.name;
    el.appendChild(lbl);

    const dur = item.metadata && item.metadata.durability !== undefined ? item.metadata.durability : 100;
    const durWrap = document.createElement('div');
    durWrap.className = 'slot-durability';
    const durBar = document.createElement('div');
    durBar.style.width = `${Math.max(0, Math.min(100, dur))}%`;
    durBar.style.background = durabilityColor(dur);
    durWrap.appendChild(durBar);
    el.appendChild(durWrap);

    if (item.weapon && item.metadata && item.metadata.attachments) {
        const modCount = Object.keys(item.metadata.attachments).filter((k) => !!item.metadata.attachments[k]).length;
        if (modCount > 0) {
            const modBadge = document.createElement('span');
            modBadge.className = 'slot-mods-badge';
            modBadge.textContent = `🔧${modCount}`;
            el.appendChild(modBadge);
        }
    }

    if (opts.reservedCount && opts.reservedCount > 0) {
        const rBadge = document.createElement('span');
        rBadge.className = 'slot-reserved-badge';
        rBadge.textContent = `🔄 x${opts.reservedCount}`;
        el.appendChild(rBadge);
        if (opts.reservedCount >= (item.count || 1)) {
            el.classList.add('slot-fully-reserved');
        }
    }

    el.addEventListener('mouseenter', () => showTradeItemInspector(item));
    if (opts.onClick) {
        el.addEventListener('click', (e) => opts.onClick(e));
    }
    if (opts.onContextMenu) {
        el.addEventListener('contextmenu', (e) => {
            e.preventDefault();
            e.stopPropagation();
            opts.onContextMenu(e);
        });
    }
    return el;
}

function renderTradeOverlay() {
    const t = tradeState.data;
    const p = state.player;
    if (!t || !p) return;

    document.getElementById('trade-header-title').textContent = `SCAMBIO CON ${String(t.partnerName || 'SOPRAVVISSUTO').toUpperCase()}`;
    document.getElementById('trade-partner-heading').textContent = `📥 OFFERTA DI ${String(t.partnerName || 'PARTNER').toUpperCase()}`;

    const bannerEl = document.getElementById('trade-status-banner');
    if (bannerEl) {
        if (t.myReady && t.theirReady) {
            bannerEl.textContent = '✅ Entrambi pronti! Trasferimento atomico in corso...';
        } else if (t.statusNote) {
            bannerEl.textContent = t.statusNote;
        } else if (t.myReady && !t.theirReady) {
            bannerEl.textContent = `⏳ Hai confermato la tua offerta. In attesa della conferma di ${t.partnerName}...`;
        } else if (!t.myReady && t.theirReady) {
            bannerEl.textContent = `✅ ${t.partnerName} ha confermato! Controlla gli oggetti e clicca "CONFERMA OFFERTA".`;
        } else {
            bannerEl.textContent = 'Clicca sugli oggetti per offrirli • CTRL + Click (o Tasto Destro) per scegliere la quantità esatta!';
        }
    }

    document.getElementById('trade-my-inv-weight').textContent = `${formatKg(p.weight)} / ${formatKg(p.maxWeight)} kg`;
    const pGrid = document.getElementById('trade-player-grid');
    pGrid.innerHTML = '';
    const inv = p.inventory || {};
    const reserved = t.reservedSlots || {};
    const maxSlots = p.maxSlots || 35;

    for (let s = 1; s <= maxSlots; s++) {
        const it = inv[String(s)] || inv[s] || null;
        const resCnt = Number(reserved[String(s)]) || 0;
        const openTradeQtyPicker = () => {
            if (!it) return;
            const avail = (it.count || 1) - resCnt;
            if (avail <= 0) return;
            openSplitModal({
                fromContainer: 'player',
                fromSlot: s,
                item: it,
                maxCount: avail,
                customAction: {
                    buttonLabel: '📤 AGGIUNGI ALL\'OFFERTA',
                    availLabel: `Disponibili da offrire: x${avail}`,
                    onConfirm: async (pickedQty) => {
                        await postNUI('updateTradeOffer', { action: 'add', fromSlot: s, count: pickedQty });
                    }
                }
            });
        };

        const slotEl = createTradeDisplaySlot(it, {
            reservedCount: resCnt,
            onClick: (e) => {
                if (!it) return;
                const avail = (it.count || 1) - resCnt;
                if (avail <= 0) return;
                if (e.ctrlKey) {
                    openTradeQtyPicker();
                    return;
                }
                const topQty = parseInt(document.getElementById('move-qty')?.value, 10);
                const addQty = (!isNaN(topQty) && topQty > 0) ? Math.min(avail, topQty) : avail;
                postNUI('updateTradeOffer', { action: 'add', fromSlot: s, count: addQty });
            },
            onContextMenu: () => {
                openTradeQtyPicker();
            }
        });
        pGrid.appendChild(slotEl);
    }

    const maxTradeSlots = t.maxTradeSlots || 12;
    const myItems = (t.myOffer && t.myOffer.items) || {};
    document.getElementById('trade-my-offer-weight').textContent = `${formatKg(t.myOffer && t.myOffer.weight)} kg`;
    const myChip = document.getElementById('trade-my-ready-chip');
    myChip.textContent = t.myReady ? '✅ CONFERMATO' : '⏳ IN PREPARAZIONE';
    myChip.classList.toggle('ready', !!t.myReady);
    document.getElementById('trade-my-panel')?.classList.toggle('is-ready', !!t.myReady);

    const myCurrStrip = document.getElementById('trade-my-currencies');
    if (myCurrStrip) {
        myCurrStrip.innerHTML = '';
        const myCurrs = (t.myOffer && t.myOffer.currencies) || {};
        getOrderedClientCurrencyKeys().forEach((accKey) => {
            const cDef = getClientCurrencyDef(accKey);
            if (!cDef || cDef.allowTrade === false) return;
            const offeredVal = Math.max(0, Math.floor(Number(myCurrs[accKey]) || 0));
            const availBal = getPlayerCurrencyBalance(accKey);
            const pill = document.createElement('button');
            pill.type = 'button';
            pill.className = `trade-curr-pill ${offeredVal > 0 ? 'has-amount' : ''} ${accKey === 'dirty_money' ? 'is-dirty' : ''}`.trim();
            pill.innerHTML = offeredVal > 0
                ? `<span>${cDef.icon || '💵'} ${formatClientCurrency(accKey, offeredVal)}</span><span class="trade-curr-clear" title="Rimuovi valuta dall'offerta">✕</span>`
                : `<span>${cDef.icon || '💵'} + ${cDef.label}</span>`;
            pill.addEventListener('click', (ev) => {
                if (offeredVal > 0 && ev.target && ev.target.closest('.trade-curr-clear')) {
                    ev.stopPropagation();
                    postNUI('updateTradeOffer', { action: 'set_currency', account: accKey, amount: 0 });
                    return;
                }
                if (availBal <= 0 && offeredVal <= 0) return;
                const maxOffer = Math.max(1, availBal);
                openSplitModal({
                    fromContainer: 'trade_currency',
                    fromSlot: 1,
                    item: { name: cDef.tokenItem || `__currency_${accKey}`, label: `Offri ${cDef.label}`, icon: cDef.icon || '💵', count: maxOffer },
                    maxCount: maxOffer,
                    initialQty: offeredVal > 0 ? offeredVal : maxOffer,
                    customAction: {
                        buttonLabel: `📤 IMPOSTA ${cDef.label.toUpperCase()}`,
                        availLabel: `Disponibili nel portafoglio: ${formatClientCurrency(accKey, availBal)}`,
                        onConfirm: async (pickedQty) => {
                            await postNUI('updateTradeOffer', { action: 'set_currency', account: accKey, amount: pickedQty });
                        }
                    }
                });
            });
            myCurrStrip.appendChild(pill);
        });
    }

    const myGrid = document.getElementById('trade-my-offer-grid');
    myGrid.innerHTML = '';
    for (let s = 1; s <= maxTradeSlots; s++) {
        const it = myItems[String(s)] || myItems[s] || null;
        const openRemoveQtyPicker = () => {
            if (!it) return;
            const curOffered = Math.max(1, Number(it.count) || 1);
            if (curOffered <= 1) {
                postNUI('updateTradeOffer', { action: 'remove', tradeSlot: s });
                return;
            }
            openSplitModal({
                fromContainer: 'trade_offer',
                fromSlot: s,
                item: it,
                maxCount: curOffered,
                customAction: {
                    buttonLabel: '↩️ RIMUOVI DALL\'OFFERTA',
                    availLabel: `Attualmente nell'offerta: x${curOffered}`,
                    onConfirm: async (pickedQty) => {
                        await postNUI('updateTradeOffer', { action: 'remove', tradeSlot: s, count: pickedQty });
                    }
                }
            });
        };

        myGrid.appendChild(createTradeDisplaySlot(it, {
            onClick: (e) => {
                if (!it) return;
                if (e.ctrlKey && (it.count || 1) > 1) {
                    openRemoveQtyPicker();
                    return;
                }
                postNUI('updateTradeOffer', { action: 'remove', tradeSlot: s });
            },
            onContextMenu: () => {
                openRemoveQtyPicker();
            }
        }));
    }

    const readyBtn = document.getElementById('btn-trade-ready');
    if (readyBtn) {
        readyBtn.classList.toggle('is-ready', !!t.myReady);
        readyBtn.textContent = t.myReady ? '↩️ ANNULLA CONFERMA' : '✅ CONFERMA OFFERTA';
    }

    const theirItems = (t.theirOffer && t.theirOffer.items) || {};
    document.getElementById('trade-their-offer-weight').textContent = `${formatKg(t.theirOffer && t.theirOffer.weight)} kg`;
    const theirChip = document.getElementById('trade-their-ready-chip');
    theirChip.textContent = t.theirReady ? '✅ PRONTO' : '⏳ STA SCEGLIENDO';
    theirChip.classList.toggle('ready', !!t.theirReady);
    document.getElementById('trade-their-panel')?.classList.toggle('is-ready', !!t.theirReady);

    const theirCurrStrip = document.getElementById('trade-their-currencies');
    if (theirCurrStrip) {
        theirCurrStrip.innerHTML = '';
        const theirCurrs = (t.theirOffer && t.theirOffer.currencies) || {};
        let anyPartnerCurr = false;
        getOrderedClientCurrencyKeys().forEach((accKey) => {
            const cDef = getClientCurrencyDef(accKey);
            const offeredVal = Math.max(0, Math.floor(Number(theirCurrs[accKey]) || 0));
            if (!cDef || offeredVal <= 0) return;
            anyPartnerCurr = true;
            const pill = document.createElement('div');
            pill.className = `trade-curr-pill has-amount readonly ${accKey === 'dirty_money' ? 'is-dirty' : ''}`.trim();
            pill.textContent = `${cDef.icon || '💵'} ${formatClientCurrency(accKey, offeredVal)} (${cDef.label})`;
            theirCurrStrip.appendChild(pill);
        });
        if (!anyPartnerCurr) {
            const emptySpan = document.createElement('span');
            emptySpan.className = 'trade-curr-empty';
            emptySpan.textContent = 'Nessuna valuta aggiunta dal partner';
            theirCurrStrip.appendChild(emptySpan);
        }
    }

    const theirGrid = document.getElementById('trade-their-offer-grid');
    theirGrid.innerHTML = '';
    for (let s = 1; s <= maxTradeSlots; s++) {
        const it = theirItems[String(s)] || theirItems[s] || null;
        theirGrid.appendChild(createTradeDisplaySlot(it));
    }
}

document.getElementById('btn-trade-ready')?.addEventListener('click', () => {
    if (!tradeState.open || !tradeState.data) return;
    postNUI('setTradeReady', { ready: !tradeState.data.myReady });
});

document.getElementById('btn-trade-clear')?.addEventListener('click', () => {
    if (!tradeState.open) return;
    postNUI('updateTradeOffer', { action: 'clear' });
});

document.getElementById('btn-trade-cancel')?.addEventListener('click', () => {
    if (!tradeState.open) return;
    postNUI('cancelTrade');
});
