/* ===================================================================
   API katmanı
   
   Fonksiyon adları backend uç noktalarıyla eşleşiyor; bir uç nokta
   değişirse düzeltilecek tek yer burası.
   =================================================================== */

const API = (() => {

    /* Backend adresi. Değiştirmek için tarayıcı konsolunda:
       localStorage.setItem('ya_api', 'http://127.0.0.1:9000') */
    const BASE = localStorage.getItem('ya_api') || 'http://127.0.0.1:8000';

    const TOKEN_KEY = 'ya_token';
    const USER_KEY  = 'ya_user';

    function token()      { return localStorage.getItem(TOKEN_KEY); }
    function setToken(t)  { localStorage.setItem(TOKEN_KEY, t); }
    function user()       { try { return JSON.parse(localStorage.getItem(USER_KEY)); }
                            catch { return null; } }
    function setUser(u)   { localStorage.setItem(USER_KEY, JSON.stringify(u)); }
    function logout() {
        localStorage.removeItem(TOKEN_KEY);
        localStorage.removeItem(USER_KEY);
        location.href = 'index.html';
    }

    /* Backend hata gövdesi {detail: "..."} veya {detail: [...]} olabiliyor.
       Pydantic doğrulama hatalarında dizi geliyor; ikisini de okunur
       tek satıra çeviriyoruz. */
    function errorText(body, status) {
        if (!body) return 'Sunucu hatası (' + status + ')';
        const d = body.detail;
        if (typeof d === 'string') return d;
        if (Array.isArray(d)) {
            return d.map(x => (x.loc ? x.loc.slice(1).join('.') + ': ' : '') + x.msg).join(', ');
        }
        return 'Sunucu hatası (' + status + ')';
    }

    class ApiError extends Error {
        constructor(status, message, code) {
            super(message);
            this.status = status;
            this.code = code;          // YA403, YA409 ... backend'in kendi kodu
        }
    }

    async function call(method, path, body) {
        const headers = { 'Accept': 'application/json' };
        if (body !== undefined) headers['Content-Type'] = 'application/json';
        const t = token();
        if (t) headers['Authorization'] = 'Bearer ' + t;

        let res;
        try {
            res = await fetch(BASE + path, {
                method,
                headers,
                body: body === undefined ? undefined : JSON.stringify(body),
            });
        } catch {
            // Ağ hatası: sunucu kapalı veya CORS engeli.
            throw new ApiError(0,
                'Backend\'e ulaşılamadı (' + BASE + '). Sunucu çalışıyor mu?');
        }

        const raw = await res.text();
        let data = null;
        if (raw) { try { data = JSON.parse(raw); } catch { data = raw; } }

        if (res.status === 401 && !path.startsWith('/auth/login')) {
            // Token süresi dolmuş veya hesap pasife alınmış.
            localStorage.removeItem(TOKEN_KEY);
            location.href = 'index.html?expired=1';
            throw new ApiError(401, 'Oturum sona erdi');
        }
        if (!res.ok) throw new ApiError(res.status, errorText(data, res.status), data && data.code);
        return data;
    }

    const get   = (p)    => call('GET', p);
    const post  = (p, b) => call('POST', p, b === undefined ? {} : b);
    const patch = (p, b) => call('PATCH', p, b);

    return {
        BASE, ApiError, token, setToken, user, setUser, logout,

        /* --- Kimlik --- */
        login: (email, password) => call('POST', '/auth/login', { email, password }),
        me:    () => get('/auth/me'),

        /* --- Yönetim --- */
        dashboard:     () => get('/admin/dashboard'),
        users:         () => get('/admin/users'),
        pendingUsers:  () => get('/admin/users/pending'),
        setUserActive: (id, isActive) => patch('/admin/users/' + id + '/active',
                                               { is_active: isActive }),

        /* --- Merkez, kategori, stok --- */
        centers:    () => get('/centers'),
        categories: () => get('/categories'),
        stocks:     (centerId) => get('/centers/' + centerId + '/stocks'),
        addStock:   (body) => post('/stocks/add', body),

        /* --- Talepler ve eşleştirme --- */
        openRequests:     () => get('/requests/open'),
        request:          (id) => get('/requests/' + id),
        matchingAnalysis: (id) => get('/requests/' + id + '/matching-analysis'),
        runMatching:      (id) => post('/requests/' + id + '/match'),
        rejectMatch:      (id) => post('/requests/' + id + '/reject-match'),
        cancelRequest:    (id, reason) => post('/requests/' + id + '/cancel', { reason }),

        /* --- Teslimat ve QR --- */
        /* history=true tamamlanmış teslimatları döndürüyor, varsayılan aktif liste. */
        centerDeliveries: (centerId, history) =>
            get('/centers/' + centerId + '/deliveries' + (history ? '?history=true' : '')),
        /* Bu iki uç FARKLI şekil döndürüyor:
             /prepare        -> {pickup_token}
             /reissue-token  -> {token, purpose, delivery_status} */
        prepare: async (id) => {
            const r = await post('/deliveries/' + id + '/prepare');
            return { token: r.pickup_token, purpose: 'PICKUP',
                     delivery_status: 'PREPARING' };
        },
        reissueToken:     (id) => post('/deliveries/' + id + '/reissue-token'),
        inspectToken:     (t)  => post('/deliveries/inspect-token', { token: t }),
        scanPickup:       (t, id) => post('/deliveries/scan-pickup',
                                          { token: t, delivery_id: id || null }),
        confirmDelivery:  (t, id) => post('/deliveries/confirm',
                                          { token: t, delivery_id: id || null }),
        cancelDelivery:   (id, reason) => post('/deliveries/' + id + '/cancel', { reason }),

        /* --- Blok zinciri --- */
        chain:         () => get('/admin/chain'),
        anchorMissing: () => post('/admin/chain/anchor-missing'),
    };
})();