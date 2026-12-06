// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * YardımAğı - Teslimat zinciri çapası
 *
 * NE İŞE YARAR
 * ------------
 * Teslimat kayıtları PostgreSQL'de bir hash zincirinde tutuluyor. O zincir
 * bir kaydın sonradan değiştirildiğini yakalıyor, ama tek başına bir açığı
 * var: veritabanına yönetici yetkisiyle giren biri kaydı değiştirip zincirin
 * tamamını yeniden hesaplayabilir. Hash üretmek için anahtar gerekmiyor,
 * SHA-256 herkese açık bir işlem.
 *
 * Bu kontrat her bloğun hash'ini veritabanının DIŞINA, blockchain'e yazıyor.
 * Zincir yeniden hesaplanırsa buradaki hash'lerle uyuşmaz ve fark edilir.
 *
 * EN ÖNEMLİ KURAL: BİR KEZ YAZILAN DEĞİŞMEZ
 * -----------------------------------------
 * anchor() aynı blok numarasına ikinci kez yazmayı reddediyor. Bu kuralın
 * olmaması bütün faydayı yok ederdi: kaydı değiştiren kişi çapayı da
 * güncelleyip izini kapatabilirdi. Kontratın sahibi bile eski bir çapayı
 * değiştiremiyor.
 *
 * NEDEN SADECE HASH YAZILIYOR
 * ---------------------------
 * Blockchain herkese açık ve kalıcı. Afetzedenin adı, telefonu, adresi
 * oraya yazılamaz - silinemez ve KVKK ile bağdaşmaz. Hash, verinin
 * değişmediğini kanıtlar ama verinin kendisini açığa çıkarmaz.
 */
contract YardimAgiAnchor {
    /// Kontratı kuran adres. immutable: kurulumdan sonra değiştirilemez.
    address public immutable owner;

    /// blok numarası -> blok hash'i
    mapping(uint256 => bytes32) private _hashes;

    /// blok numarası -> çapalandığı an (zincirin kendi saati)
    mapping(uint256 => uint256) private _times;

    /// Toplam çapalanmış blok sayısı. Panelde göstermek için.
    uint256 public anchorCount;

    /**
     * Her çapalamada yayılan olay.
     *
     * Olaylar kalıcı kayıt olarak zincirde duruyor ve dışarıdan
     * dinlenebiliyor. Web paneli isterse geçmişi bu olaylardan okuyabilir.
     */
    event Anchored(uint256 indexed blockIndex, bytes32 blockHash, uint256 timestamp);

    error NotOwner();
    error AlreadyAnchored(uint256 blockIndex);
    error EmptyHash();

    constructor() {
        owner = msg.sender;
    }

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    /**
     * Bir bloğun hash'ini zincire yazar.
     *
     * Yalnızca kontratı kuran adres çağırabilir. Bu, rastgele birinin
     * sahte çapa yazmasını engelliyor.
     *
     * blockHash: PostgreSQL'deki blocks.current_hash değeri, 32 bayt.
     *            Veritabanında 64 karakterlik onaltılık metin olarak duruyor;
     *            API onu 0x ile başlayan bytes32'ye çeviriyor.
     */
    function anchor(uint256 blockIndex, bytes32 blockHash) external onlyOwner {
        if (blockHash == bytes32(0)) revert EmptyHash();
        if (_hashes[blockIndex] != bytes32(0)) revert AlreadyAnchored(blockIndex);

        _hashes[blockIndex] = blockHash;
        _times[blockIndex] = block.timestamp;
        anchorCount += 1;

        emit Anchored(blockIndex, blockHash, block.timestamp);
    }

    /// Bir bloğun zincire yazılmış hash'i. Çapalanmamışsa sıfır döner.
    function hashOf(uint256 blockIndex) external view returns (bytes32) {
        return _hashes[blockIndex];
    }

    /// Bir bloğun çapalandığı an. Çapalanmamışsa sıfır döner.
    function anchoredAt(uint256 blockIndex) external view returns (uint256) {
        return _times[blockIndex];
    }

    /**
     * Doğrulama: elinizdeki hash, zincirde yazan hash ile aynı mı?
     *
     * Sunumdaki kurcalama gösteriminin dayandığı fonksiyon bu. Veritabanı
     * baştan yeniden hesaplansa bile buradaki hash değişmediği için false
     * döner.
     *
     * Çapalanmamış blok için de false döner - "bilinmiyor" ile "uyuşmuyor"
     * ayrımını çağıran taraf hashOf() ile yapar.
     */
    function verify(uint256 blockIndex, bytes32 blockHash) external view returns (bool) {
        bytes32 kayitli = _hashes[blockIndex];
        return kayitli != bytes32(0) && kayitli == blockHash;
    }
}
