/* ===================================================================
   QR üretme ve gösterme
   
   Ham token yalnızca üretildiği anda görünüyor. Veritabanında
   yalnızca özeti saklanıyor, ham hali hiçbir yerde tutulmuyor.
   Kaybolursa yenisi üretilir ve eski aynı anda geçersizleşir -
   iki geçerli QR hiçbir zaman aynı anda var olmaz.
   =================================================================== */

const QR = (() => {

    /* Kütüphane dış kaynaktan geliyor. Yüklenemezse panel çalışmaya
       devam ediyor, yalnızca kare yerine ham token gösteriliyor:
       sunum sırasında internet yoksa akış durmasın. */
    async function render(target, text) {
        const ready = await Shell.loadQrLibrary();
        if (ready && window.QRCode) {
            target.innerHTML = '';
            new QRCode(target, {
                text, width: 220, height: 220,
                colorDark: '#0B5D3C', colorLight: '#ffffff',
                correctLevel: QRCode.CorrectLevel.M,
            });
        } else {
            target.innerHTML = `<p class="muted small" style="padding:30px 10px">
                QR görüntüsü oluşturulamadı (kütüphane yüklenemedi).
                Ham token aşağıda.</p>`;
        }
    }

    function body(deliveryId, data) {
        const purpose = data.purpose === 'PICKUP'
            ? 'PICKUP · Merkezden çıkış'
            : 'DROPOFF · Teslim onayı';
        return `
          <div style="text-align:center">
            <div style="display:inline-block;padding:16px;background:#fff;
                        border:1px solid var(--line);border-radius:16px">
              <div id="qr-target"></div>
            </div>
          </div>
          <div class="mt">
            ${UI.infoRow('Teslimat', '#TS-' + deliveryId)}
            ${UI.infoRow('Amaç', '<span class="badge blue">' + UI.escape(purpose) + '</span>')}
            ${UI.infoRow('Teslimat durumu', UI.statusBadge(data.delivery_status))}
          </div>
          <label class="label mt">Ham token</label>
          <input type="text" class="mono" readonly value="${UI.escape(data.token)}"
                 style="width:100%" onclick="this.select()">
          <p class="muted small" style="margin-top:10px">
            Bu değer <b>yalnızca şimdi</b> görünüyor. Kaybolursa yenisini üretin —
            eskisi o anda geçersizleşir.</p>`;
    }

    /* Hazırlama sonrası doğrudan gösterim */
    async function show(deliveryId, data, after) {
        const host = UI.modal('PICKUP QR kodu', body(deliveryId, data), '440px');
        await render(host.querySelector('#qr-target'), data.token);
        UI.ok('Paket hazırlandı, QR üretildi');
        if (after) after();
    }

    /* Yenileme penceresi: önce uyarı, onaydan sonra üretim */
    function reissueModal(deliveryId, after) {
        const host = UI.modal('QR kodunu yenile', `
          <p class="muted" style="margin-bottom:16px">
            Gönüllü QR'ı kaybettiyse veya süresi dolduysa yenisini üretin.
            <b>Eski token aynı anda geçersiz olur.</b></p>
          <button class="btn" id="create" style="width:100%">
            #TS-${deliveryId} için yeni QR üret</button>
          <div id="result" class="mt"></div>`, '440px');

        host.querySelector('#create').addEventListener('click', async (e) => {
            e.target.disabled = true;
            e.target.textContent = 'Üretiliyor…';
            try {
                const data = await API.reissueToken(deliveryId);
                host.querySelector('#result').innerHTML = body(deliveryId, data);
                await render(host.querySelector('#qr-target'), data.token);
                e.target.remove();
                UI.ok('Yeni QR üretildi, eskisi geçersiz');
                if (after) after();
            } catch (err) {
                UI.showError(err);
                e.target.disabled = false;
                e.target.textContent = 'Tekrar dene';
            }
        });
    }

    return { render, body, show, reissueModal };
})();
