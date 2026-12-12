/* ===================================================================
   Arayüz yardımcıları

   Rozet, ikon, bildirim, pencere gibi her sayfada tekrar eden
   parçalar. Sayfalar bunları çağırıyor, kendi HTML'ini sıfırdan
   yazmıyor - görünüm tek yerden değişsin diye.
   =================================================================== */

const UI = (() => {

    /* HTML kaçışı. Adres, merkez adı, iptal gerekçesi gibi alanlar
       kullanıcıdan geliyor; doğrudan innerHTML'e verilirse içindeki
       < > karakterleri sayfayı bozar veya betik çalıştırır. */
    function escape(s) {
        if (s === null || s === undefined) return '';
        return String(s)
            .replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;')
            .replaceAll('"', '&quot;').replaceAll("'", '&#39;');
    }

    /* Tek tip çizgi ikonlar; dolgu yok, mobildeki dille aynı olsun diye. */
    const PATHS = {
        home:    '<path d="M3 11l9-8 9 8M5 10v10h5v-6h4v6h5V10"/>',
        list:    '<path d="M8 6h13M8 12h13M8 18h13M3 6h.01M3 12h.01M3 18h.01"/>',
        box:     '<path d="M21 8l-9-5-9 5 9 5 9-5zM3 8v8l9 5 9-5V8"/>',
        truck:   '<path d="M1 3h15v13H1zM16 8h4l3 3v5h-7zM5.5 19a2 2 0 1 0 0-4 2 2 0 0 0 0 4zM18.5 19a2 2 0 1 0 0-4 2 2 0 0 0 0 4z"/>',
        qr:      '<path d="M3 3h7v7H3zM14 3h7v7h-7zM3 14h7v7H3zM14 14h3v3h-3zM18 18h3v3h-3z"/>',
        chain:   '<path d="M10 13a5 5 0 0 0 7.5.5l3-3a5 5 0 0 0-7-7l-1.7 1.7M14 11a5 5 0 0 0-7.5-.5l-3 3a5 5 0 0 0 7 7l1.7-1.7"/>',
        shield:  '<path d="M12 2l8 4v6c0 5-3.4 8.7-8 10-4.6-1.3-8-5-8-10V6z"/>',
        warn:    '<path d="M12 9v4M12 17h.01M10.3 3.9L1.8 18a2 2 0 0 0 1.7 3h17a2 2 0 0 0 1.7-3L13.7 3.9a2 2 0 0 0-3.4 0z"/>',
        person:  '<path d="M20 21v-2a4 4 0 0 0-4-4H8a4 4 0 0 0-4 4v2M12 11a4 4 0 1 0 0-8 4 4 0 0 0 0 8z"/>',
        arrow:   '<path d="M7 17L17 7M9 7h8v8"/>',
        mail:    '<path d="M4 4h16v16H4zM22 6l-10 7L2 6"/>',
        lock:    '<path d="M5 11h14v10H5zM8 11V7a4 4 0 0 1 8 0v4"/>',
        refresh: '<path d="M21 2v6h-6M3 22v-6h6M3.5 9a9 9 0 0 1 14.9-3.4L21 8M20.5 15a9 9 0 0 1-14.9 3.4L3 16"/>',
    };

    function icon(name, size) {
        const d = PATHS[name] || PATHS.box;
        const s = size || 20;
        return `<svg width="${s}" height="${s}" viewBox="0 0 24 24" fill="none"
                 stroke="currentColor" stroke-width="1.9" stroke-linecap="round"
                 stroke-linejoin="round">${d}</svg>`;
    }

    /* Aciliyet ve durum değerleri backend'den İngilizce geliyor;
       ekranda Türkçe göstermek için tek sözlük. */
    // Değerler request_urgency enum'undan birebir alındı:
    // LOW, MEDIUM, HIGH, CRITICAL. Burada olmayan bir değer gelirse
    // rozet İngilizce ham metni gösterir, o yüzden dördü de yazılı.
    const URGENCY = {
        CRITICAL: ['Kritik', 'critical'], HIGH:   ['Yüksek', 'high'],
        MEDIUM:   ['Orta',   'grey'],     LOW:    ['Düşük',  'grey'],
    };
    const STATUS = {
        OPEN:       ['Açık', 'open'],         MATCHED:   ['Eşleşti', 'blue'],
        ASSIGNED:   ['Üstlenildi', 'blue'],   PREPARING: ['Hazırlanıyor', 'high'],
        IN_TRANSIT: ['Yolda', 'blue'],        DELIVERED: ['Teslim edildi', 'open'],
        CANCELLED:  ['İptal', 'grey'],        FULFILLED: ['Tamamlandı', 'open'],
    };

    function urgencyBadge(key) {
        const [label, cls] = URGENCY[key] || [key || '-', 'grey'];
        return `<span class="badge ${cls}">${escape(label)}</span>`;
    }
    function statusBadge(key) {
        const [label, cls] = STATUS[key] || [key || '-', 'grey'];
        return `<span class="badge ${cls}">${escape(label)}</span>`;
    }

    /* items alanı jsonb dizisi: [{category_name, quantity, unit}, ...] */
    function itemList(arr, max) {
        if (!Array.isArray(arr) || !arr.length) return '<span class="muted">-</span>';
        const n = max || arr.length;
        // Parçalar tek tek kaçırılıyor; birleşmiş metni ikinci kez
        // kaçırmak & işaretlerini bozardı.
        const text = arr.slice(0, n)
            .map(x => escape(x.category_name || x.name || x.category_code) +
                      ' · ' + escape(x.quantity) + ' ' + escape(x.unit || ''))
            .join('&nbsp; · &nbsp;');
        const rest = arr.length - n;
        return text + (rest > 0 ? ` <span class="muted">+${rest} kalem</span>` : '');
    }

    function formatDate(s) {
        if (!s) return '-';
        const d = new Date(s);
        if (isNaN(d)) return '-';
        return d.toLocaleString('tr-TR',
            { day: '2-digit', month: '2-digit', year: 'numeric',
              hour: '2-digit', minute: '2-digit' });
    }

    function shortHash(h, head, tail) {
        if (!h) return '-';
        const a = head || 10, b = tail || 6;
        return h.length <= a + b ? h : h.slice(0, a) + '…' + h.slice(-b);
    }

    function empty(message) {
        return `<div class="empty">${icon('box', 42)}<div>${escape(message)}</div></div>`;
    }
    function loading() {
        return '<div class="loading">Yükleniyor…</div>';
    }

    /* --- Bildirim --- */
    function notify(message, kind) {
        let host = document.getElementById('toasts');
        if (!host) {
            host = document.createElement('div');
            host.id = 'toasts';
            document.body.appendChild(host);
        }
        const el = document.createElement('div');
        el.className = 'toast ' + (kind || '');
        el.textContent = message;
        host.appendChild(el);
        setTimeout(() => el.remove(), kind === 'bad' ? 6000 : 3800);
    }
    const ok  = (m) => notify(m, 'ok');
    const bad = (m) => notify(m, 'bad');

    /* Hata nesnesini okunur mesaja çevirip gösterir. Kullanıcıya
       YA403 gibi kodu değil, cümleyi gösteriyoruz. */
    function showError(e) {
        console.error(e);
        bad(e && e.message ? e.message : 'Beklenmeyen hata');
    }

    /* --- Pencere --- */
    function modal(title, bodyHtml, width) {
        closeModal();
        const overlay = document.createElement('div');
        overlay.className = 'overlay';
        overlay.id = 'overlay';
        overlay.innerHTML = `
            <div class="modal" style="${width ? 'max-width:' + width : ''}">
              <div class="modal-head">
                <h3>${escape(title)}</h3>
                <button class="close" onclick="UI.closeModal()">&times;</button>
              </div>
              <div class="modal-body" id="modal-body">${bodyHtml}</div>
            </div>`;
        overlay.addEventListener('click', (e) => { if (e.target === overlay) closeModal(); });
        document.body.appendChild(overlay);
        return document.getElementById('modal-body');
    }
    function closeModal() {
        const el = document.getElementById('overlay');
        if (el) el.remove();
    }
    document.addEventListener('keydown', (e) => { if (e.key === 'Escape') closeModal(); });

    function infoRow(key, value) {
        return `<div class="info-row"><span class="k">${escape(key)}</span>
                <span class="v">${value}</span></div>`;
    }

    return { escape, icon, urgencyBadge, statusBadge, itemList, formatDate, shortHash,
             empty, loading, notify, ok, bad, showError, modal, closeModal, infoRow };
})();