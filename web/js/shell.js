/* ===================================================================
   Kabuk - her sayfada çalışan ortak parça

   Panelde yedi ayrı HTML sayfası var. Yan menü ve oturum kontrolü
   hepsinde aynı; yedi dosyaya yedi kez yazmak yerine burada bir kez
   yazılıp hepsinden çağrılıyor.

   Menüye yeni bir ekran eklemek için tek yer değişiyor: aşağıdaki
   MENU dizisi. Sayfaların HTML'i buna dokunmuyor.

   HER SAYFANIN KENDİ TASARIMI VAR
   -------------------------------
   Ortak olan sadece bu kabuk ve style.css'teki renk/kart tanımları.
   Her sayfanın kendi yerleşimi kendi HTML dosyasındaki <style>
   bloğunda duruyor.
   =================================================================== */

const Shell = (() => {

    const MENU = [
        ['dashboard.html',  'home',    'Genel Bakış'],
        ['requests.html',   'list',    'Talepler ve Eşleştirme'],
        ['stock.html',      'box',     'Merkez Stok Yönetimi'],
        ['tasks.html',      'truck',   'Görevler ve Paketleme'],
        ['qr.html',         'qr',      'QR Göster / Yenile'],
        ['deliveries.html', 'person',  'Teslimat Takibi'],
        ['chain.html',      'chain',   'Blockchain Denetimi'],
    ];

    function render() {
        // Oturum yoksa hiçbir sayfa açılmasın. Asıl koruma backend'de
        // (uç noktalar token'sız 401 veriyor); bu sadece kullanıcıyı
        // boş bir ekranla baş başa bırakmamak için.
        if (!API.token()) { location.replace('index.html'); return false; }

        const current = location.pathname.split('/').pop() || 'dashboard.html';
        const u = API.user() || {};
        const sidebar = document.querySelector('.sidebar');
        if (!sidebar) return true;

        sidebar.innerHTML = `
          <div class="sidebar-head">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6"
                 stroke-linecap="round" stroke-linejoin="round">
              <path d="M12 10.5c0-1.4 1.1-2.5 2.5-2.5S17 9.1 17 10.5c0 2.2-3.2 4-5 5.3
                       -1.8-1.3-5-3.1-5-5.3C7 9.1 8.1 8 9.5 8S12 9.1 12 10.5z"/>
              <path d="M3 15l4.5 3.6c.5.4 1.1.6 1.8.6H16c1.1 0 2-.9 2-2"/>
            </svg>
            <div>
              <div class="brand">YardımAğı</div>
              <div class="role">Yönetici Paneli</div>
            </div>
          </div>

          <nav class="sidebar-nav">
            ${MENU.map(([href, ic, label]) => `
              <a href="${href}" class="${href === current ? 'active' : ''}">
                ${UI.icon(ic, 19)} <span>${label}</span></a>`).join('')}
          </nav>

          <div class="sidebar-foot">
            <div class="who">${UI.escape(u.name || 'Yönetici')}</div>
            <div class="mail">${UI.escape(u.email || '')}</div>
            <button id="logout">Çıkış Yap</button>
          </div>`;

        document.getElementById('logout')
            .addEventListener('click', () => API.logout());
        return true;
    }

    /* Sayfa yüklenemezse hep aynı hata kartı. Her sayfada ayrı mesaj
       yazmak yerine tek yerden. */
    function errorCard(host, e) {
        console.error(e);
        host.innerHTML = `
          <div class="card">
            <h3 style="color:var(--red)">Sayfa yüklenemedi</h3>
            <p class="desc">${UI.escape(e && e.message ? e.message : 'Bilinmeyen hata')}</p>
            <div class="row mt">
              <button class="btn secondary" onclick="location.reload()">Tekrar dene</button>
            </div>
            <p class="muted small mt">
              Backend adresi: <span class="mono">${UI.escape(API.BASE)}</span><br>
              Sunucu kapalıysa <span class="mono">uvicorn app.main:app --reload</span>
              komutunu çalıştırın. Panel farklı bir adresten servis ediliyorsa
              backend'in CORS listesine o adresi ekleyin.</p>
          </div>`;
    }

    /* Her sayfa bunu çağırıyor: kabuğu çizer, sayfanın kendi yükleme
       işini çalıştırır, hatayı tek biçimde yakalar. */
    function init(loadPage) {
        if (!render()) return;
        const host = document.getElementById('page');
        Promise.resolve()
            .then(() => loadPage(host))
            .catch((e) => errorCard(host, e));
    }

    /* QR kütüphanesi yalnızca ihtiyaç duyan sayfalarda yükleniyor
       (qr.html ve tasks.html). Diğer sayfalar dış kaynağa istek atmıyor. */
    function loadQrLibrary() {
        return new Promise((resolve) => {
            if (window.QRCode) return resolve(true);
            const s = document.createElement('script');
            s.src = 'https://cdnjs.cloudflare.com/ajax/libs/qrcodejs/1.0.0/qrcode.min.js';
            s.onload  = () => resolve(true);
            s.onerror = () => { console.warn('QR kütüphanesi yüklenemedi'); resolve(false); };
            document.head.appendChild(s);
        });
    }

    /* --- Merkez seçimi ------------------------------------------
       Stok, görevler ve teslimat sayfaları aynı seçiciyi kullanıyor.
       Seçim tarayıcıda saklanıyor: kullanıcı sayfalar arasında
       gezerken aynı merkezde kalıyor.                              */
    let _centers = null;

    async function centers() {
        if (!_centers) _centers = await API.centers();
        return _centers;
    }

    function selectedCenter() { return Number(localStorage.getItem('ya_center')) || null; }
    function selectCenter(id) { localStorage.setItem('ya_center', id); }

    /* Yatay sekme biçiminde merkez seçici. Açılır listeye göre
       avantajı: kaç merkez olduğu ve hangisinde olunduğu tek bakışta
       görünüyor. */
    async function centerTabs(hostId, onChange) {
        const list = await centers();
        const host = document.getElementById(hostId);
        if (!list.length) { host.innerHTML = '<p class="muted">Merkez yok</p>'; return null; }

        let current = selectedCenter();
        if (!list.some(x => x.id === current)) current = list[0].id;
        selectCenter(current);

        host.innerHTML = list.map(x =>
            `<button class="center-tab ${x.id === current ? 'active' : ''}"
                     data-center="${x.id}">${UI.escape(x.name)}</button>`).join('');

        host.addEventListener('click', (e) => {
            const b = e.target.closest('[data-center]');
            if (!b) return;
            host.querySelectorAll('.center-tab').forEach(x => x.classList.remove('active'));
            b.classList.add('active');
            selectCenter(Number(b.dataset.center));
            onChange(Number(b.dataset.center));
        });

        return current;
    }

    return { init, render, errorCard, loadQrLibrary, MENU,
             centers, selectedCenter, selectCenter, centerTabs };
})();