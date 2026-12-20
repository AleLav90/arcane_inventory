// Translate only display nodes. The inventory state, action IDs and item metadata stay unchanged.
const InventoryLanguage = (() => {
    const picker = document.getElementById('inventory-language');
    const originals = new WeakMap();
    const attrs = ['title', 'placeholder', 'aria-label', 'alt'];
    let labels = new Map(), phrases, observer;
    function text(value) {
        if (!value || typeof value !== 'string' || !phrases) return value;
        if (labels.has(value)) return labels.get(value);
        const trimmed = value.trim();
        if (labels.has(trimmed)) return value.replace(trimmed, () => labels.get(trimmed));
        if (!/[a-zÀ-ÿ]/i.test(value)) return value;
        return value.replace(phrases, match => labels.get(match));
    }

    function translate(node, attr) {
        const value = attr ? node.getAttribute(attr) : node.data;
        if (!value || !value.trim()) return;
        const saved = originals.get(node) || {};
        const previous = saved[attr];
        const source = previous && previous.output === value ? previous.source : value;
        const output = text(source);
        if (output !== source || previous) {
            saved[attr] = {source, output};
            originals.set(node, saved);
        }
        if (value === output) return;
        if (attr) node.setAttribute(attr, output);
        else node.data = output;
    }

    function visit(node) {
        if (node.nodeType === Node.TEXT_NODE) {
            if (node.data.trim() && node.parentElement && !node.parentElement.closest('script,style,select,#ui-player-name,[data-no-i18n]')) translate(node, '');
        } else if (node.nodeType === Node.ELEMENT_NODE) {
            for (const attr of attrs) if (node.hasAttribute(attr)) translate(node, attr);
            for (const child of node.childNodes) visit(child);
        }
    }

    function watch() {
        observer.observe(document.body, {subtree:true, childList:true, characterData:true,
            attributes:true, attributeFilter:attrs});
    }

    function apply({code, languages, messages}) {
        if (observer) observer.disconnect();
        document.documentElement.lang = code;
        picker.replaceChildren(...Object.entries(languages).map(([id, name]) => new Option(name, id)));
        picker.value = code;
        labels = new Map(Object.entries(messages));
        for (const [k,v] of Object.entries(messages)) {
            if (!labels.has(k.toUpperCase())) labels.set(k.toUpperCase(), v.toUpperCase());
        }
        // Match complete phrases in composite labels such as "Indossati" after a counter.
        const keys = [...labels.keys()].filter(k => k.length > 2 && !/%[ds]/.test(k))
            .sort((a,b) => b.length-a.length).map(k => k.replace(/[.*+?^\x24{}()|[\]\\]/g, '\\$&'));
        phrases = keys.length ? new RegExp('(?<![\\p{L}_])(?:' + keys.join('|') + ')(?![\\p{L}_])', 'gu') : null;
        visit(document.body);
        observer = new MutationObserver(records => {
            observer.disconnect();
            try {
                for (const rec of records) {
                    if (!rec.target.isConnected) continue;
                    if (rec.type === 'attributes') translate(rec.target, rec.attributeName);
                    else if (rec.type === 'characterData') visit(rec.target);
                    else for (const node of rec.addedNodes) if (node.isConnected) visit(node);
                }
            } finally { watch(); }
        });
        watch();
    }

    async function select(code) {
        picker.disabled = true;
        try {
            const response = await fetch('https://' + GetParentResourceName() + '/inventoryLocale', {
                method:'POST', headers:{'Content-Type':'application/json'}, body:JSON.stringify({code})
            });
            if (!response.ok) throw new Error(response.statusText);
            apply(await response.json());
        } catch (err) {
            picker.value = document.documentElement.lang;
            console.warn('[arcane_inventory] Language unavailable', err);
        } finally { picker.disabled = false; }
    }

    picker.addEventListener('change', () => select(picker.value));
    if (window.GetParentResourceName) select();
    return {text};
})();
