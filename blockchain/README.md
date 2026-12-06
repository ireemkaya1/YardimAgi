# Blockchain katmanı — kurulum ve kullanım

Teslimat blokları PostgreSQL'de bir hash zincirinde tutuluyor. Bu klasör, her bloğun
hash'ini **veritabanının dışına**, bir Ethereum ağındaki akıllı kontrata yazan katmanı
içeriyor.

Neden gerekli: hash üretmek için anahtar gerekmiyor. Veritabanına yönetici yetkisiyle
giren biri kaydı değiştirip zincirin tamamını yeniden hesaplayabilir ve içeriden bakınca
her şey tutarlı görünür. Kontrattaki hash'ler onun erişemediği yerde durduğu için
uyuşmazlık ortaya çıkar.

---

## Kurulum

Dört terminal açık olacak: Docker, Hardhat düğümü, backend, komutlar.

### 1. Node.js

`node --version` çalışmıyorsa [nodejs.org](https://nodejs.org) üzerinden LTS sürümü kurun.

### 2. Paketleri kurun

```
cd blockchain
npm install
```

### 3. Yerel zinciri başlatın

```
npx hardhat node
```

20 test hesabı listeler ve dinlemeye başlar. **Bu terminali kapatmayın** — kapanırsa
zincir sıfırlanır, kontratı yeniden kurmanız gerekir.

### 4. Kontratı kurun

Yeni bir terminalde:

```
cd blockchain
npm run deploy
```

Çıktının sonundaki `KONTRAT ADRESI` satırını kopyalayın.

### 5. Backend'i ayarlayın

`backend/.env` dosyasına:

```
CHAIN_RPC_URL=http://127.0.0.1:8545
CHAIN_CONTRACT_ADDRESS=4. adımdaki adres
```

Paketi kurun ve sunucuyu yeniden başlatın:

```
cd backend
pip install web3
uvicorn app.main:app --reload
```

### 6. Veritabanını güncelleyin

`05_capa.sql` yeni tablo eklediği için bir kez sıfırlama gerekiyor:

```
cd database
docker compose down -v
docker compose up -d
```

---

## Doğrulama

Admin hesabıyla `GET /admin/chain`. Yanıtta şunlar olmalı:

```json
"anchoring_enabled": true,
"chain": { "chain_id": 31337, "contract": "0x...", "anchor_count": 0 }
```

`anchoring_enabled: false` geliyorsa `.env` okunmamıştır — sunucuyu yeniden başlatın.

Sonra `POST /admin/chain/anchor-missing` çağırın: başlangıç bloğu çapalanır.

Bir teslimat akışı çalıştırın. `confirm` yanıtında:

```json
"capa": "capalandi",
"tx_hash": "0x..."
```

`GET /admin/chain` artık her blokta `anchor_ok: true` göstermeli.

---

## Sunum: iki aşamalı kurcalama

Bu gösterim, "madem hash zinciri zaten yakalıyor, blockchain'e ne gerek var" sorusunun
cevabı. Tek aşamalı yaparsanız o soru cevapsız kalır.

### Birinci aşama — basit kurcalama

```
docker compose exec db psql -U postgres -d yardimagi -c "ALTER TABLE deliveries DISABLE TRIGGER USER; UPDATE deliveries SET delivered_verified_by = 2 WHERE id = 1; ALTER TABLE deliveries ENABLE TRIGGER USER; SELECT fn_chain_is_valid();"
```

`f` döner. İç zincir yakaladı.

Anlatılacak: teslimatı kimin onayladığı değiştirildi, blok hash'i artık kayda uymuyor.

### İkinci aşama — saldırgan zinciri yeniden hesaplıyor

```
docker compose exec db psql -U postgres -d yardimagi -c "ALTER TABLE blocks DISABLE TRIGGER USER; UPDATE blocks b SET delivery_hash = fn_delivery_hash(b.delivery_id), current_hash = fn_block_hash(b.block_index, fn_delivery_hash(b.delivery_id), b.previous_hash, b.block_timestamp) WHERE b.delivery_id IS NOT NULL; ALTER TABLE blocks ENABLE TRIGGER USER; SELECT fn_chain_is_valid();"
```

Şimdi `t` döner. İç zincir **aldatıldı** — hash üretmek için anahtar gerekmiyor.

Sonra `GET /admin/chain`:

```json
"valid": true,
"anchors_valid": false,
"blocks": [ { "block_index": 1, "block_hash_ok": true, "anchor_ok": false } ]
```

Anlatılacak: veritabanının içindeki her kontrol "tamam" diyor, ama kontrattaki hash
değişmediği için uyuşmazlık ortaya çıktı. Saldırganın erişemediği tek yer orası.

Testten sonra `docker compose down -v` ile sıfırlayın.

---

## Sunum için Sepolia işlemi (isteğe bağlı, ~1 saat)

Demo yerelde çalışsın, ama elinizde kamuya açık bir kanıt olsun:

1. MetaMask ile bir test cüzdanı açın, Sepolia ağına geçin
2. Bir faucet'ten ücretsiz test ETH alın
3. `blockchain/.env` dosyasına `SEPOLIA_RPC_URL` ve `SEPOLIA_PRIVATE_KEY` yazın
4. `npm run deploy:sepolia`
5. `backend/.env`'i geçici olarak Sepolia'ya çevirip bir teslimat akışı çalıştırın
6. Dönen `tx_hash` değerini `sepolia.etherscan.io` adresinde aratın, ekran görüntüsünü
   slayta koyun
7. `.env`'i yerel ayarlara geri alın

Gerçek cüzdanınızın anahtarını kullanmayın. Yalnızca bu iş için açtığınız test hesabı.

---

## Bilinmesi gerekenler

**Çapalama başarısız olursa teslimat iptal edilmez.** Sahada paket teslim edilmişken
"blockchain'e ulaşılamadı" diye onayı geri almak yanlış olurdu. Blok çapasız kalır,
yanıtta `capa: "atilamadi"` yazar, `POST /admin/chain/anchor-missing` ile sonradan
tamamlanır.

**Bir kez çapalanan blok değiştirilemez.** Kontrat aynı blok numarasına ikinci yazmayı
reddediyor. Bu kuralın olmaması bütün faydayı yok ederdi: kaydı değiştiren kişi çapayı
da güncelleyip izini kapatabilirdi.

**Zincire kişisel veri yazılmıyor.** Blockchain herkese açık ve kalıcı; afetzedenin adı
veya telefonu oraya yazılamaz. Yalnızca hash gidiyor — verinin değişmediğini kanıtlar
ama veriyi açığa çıkarmaz.
