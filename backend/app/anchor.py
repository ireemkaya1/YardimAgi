"""
Blok hash'lerini blockchain'e çapalama.

NE PROBLEMİ ÇÖZÜYOR
-------------------
Hash zinciri bir kaydın sonradan değiştirildiğini yakalıyor. Ama hash
üretmek için anahtar gerekmiyor: veritabanına yönetici yetkisiyle giren
biri kaydı değiştirip zincirin tamamını yeniden hesaplayabilir ve her şey
tutarlı görünür.

Bu modül her bloğun hash'ini veritabanının DIŞINA, blockchain'e yazıyor.
Zincir yeniden hesaplanırsa oradaki hash'lerle uyuşmaz.

TASARIM
-------
web3 çağrıları eşzamanlı (senkron) çalışıyor ve bir işlemin onaylanması
saniyeler sürebiliyor. Doğrudan çağrılsaydı bütün API o süre boyunca
donardı, çünkü FastAPI tek bir olay döngüsünde çalışıyor. Bu yüzden
dışarıya açık fonksiyonlar async ve işi asyncio.to_thread içinde
yapıyorlar - mail.py ile aynı yöntem.

YAPILANDIRMA YOKSA
------------------
Uygulama çökmüyor, çapalama sessizce devre dışı kalıyor ve bloklar
çapasız yazılıyor. GET /admin/chain bunu `anchored: false` diye
gösteriyor. Böylece blockchain kurmadan da sistem çalışıyor.

YEREL AĞ VE SEPOLIA
-------------------
Yerel Hardhat düğümünde hesaplar kilitli değil, yani özel anahtara gerek
yok: düğüm imzalıyor. Sepolia gibi gerçek bir ağda imzalamak gerekiyor;
o zaman CHAIN_PRIVATE_KEY tanımlanır ve işlem burada imzalanır.

Demoyu yerelde yapmanız önerilir: ücretsiz, anında ve sunum sırasında ağ
sorunu çıkmaz.
"""
import asyncio
import os

try:
    from web3 import Web3
except ImportError:  # paket kurulu değilse uygulama yine de açılmalı
    Web3 = None

RPC_URL = os.getenv("CHAIN_RPC_URL", "").strip()
CONTRACT_ADDRESS = os.getenv("CHAIN_CONTRACT_ADDRESS", "").strip()
PRIVATE_KEY = os.getenv("CHAIN_PRIVATE_KEY", "").strip()
TIMEOUT = int(os.getenv("CHAIN_TX_TIMEOUT", "30"))

# Kontratın yalnızca kullandığımız fonksiyonları. Hardhat'in ürettiği
# artifacts/ klasörüne bağımlı olmamak için buraya gömülü: dosya yolu
# değişirse veya artifacts silinirse backend çalışmaya devam etsin.
ABI = [
    {
        "inputs": [
            {"internalType": "uint256", "name": "blockIndex", "type": "uint256"},
            {"internalType": "bytes32", "name": "blockHash", "type": "bytes32"},
        ],
        "name": "anchor",
        "outputs": [],
        "stateMutability": "nonpayable",
        "type": "function",
    },
    {
        "inputs": [{"internalType": "uint256", "name": "blockIndex", "type": "uint256"}],
        "name": "hashOf",
        "outputs": [{"internalType": "bytes32", "name": "", "type": "bytes32"}],
        "stateMutability": "view",
        "type": "function",
    },
    {
        "inputs": [
            {"internalType": "uint256", "name": "blockIndex", "type": "uint256"},
            {"internalType": "bytes32", "name": "blockHash", "type": "bytes32"},
        ],
        "name": "verify",
        "outputs": [{"internalType": "bool", "name": "", "type": "bool"}],
        "stateMutability": "view",
        "type": "function",
    },
    {
        "inputs": [],
        "name": "anchorCount",
        "outputs": [{"internalType": "uint256", "name": "", "type": "uint256"}],
        "stateMutability": "view",
        "type": "function",
    },
]


def capalama_acik() -> bool:
    """Çapalama yapılandırılmış mı? Uç noktalar buna bakarak karar veriyor."""
    return bool(Web3 and RPC_URL and CONTRACT_ADDRESS)


def _baglan():
    """
    Web3 bağlantısı ve kontrat nesnesi.

    Her çağrıda yeniden kuruluyor. Havuzlanmıyor çünkü çapalama teslimat
    başına bir kez oluyor; bağlantı kurma maliyeti burada önemsiz ve
    kodun anlaşılması kolay kalıyor.
    """
    w3 = Web3(Web3.HTTPProvider(RPC_URL, request_kwargs={"timeout": TIMEOUT}))
    kontrat = w3.eth.contract(
        address=Web3.to_checksum_address(CONTRACT_ADDRESS), abi=ABI
    )
    return w3, kontrat


def _hex_to_bytes32(h: str) -> bytes:
    """
    Veritabanındaki 64 karakterlik hash'i kontratın beklediği 32 bayta
    çevirir. Hash orada 0x öneki olmadan duruyor; gelirse atılıyor.
    """
    h = h.strip().lower().removeprefix("0x")
    if len(h) != 64:
        raise ValueError(f"hash 64 karakter olmalı, {len(h)} geldi")
    return bytes.fromhex(h)


def _capala_sync(block_index: int, current_hash: str) -> dict:
    w3, kontrat = _baglan()
    cagri = kontrat.functions.anchor(block_index, _hex_to_bytes32(current_hash))

    if PRIVATE_KEY:
        # Gerçek ağ: işlemi burada imzalıyoruz.
        hesap = w3.eth.account.from_key(PRIVATE_KEY)
        islem = cagri.build_transaction(
            {
                "from": hesap.address,
                "nonce": w3.eth.get_transaction_count(hesap.address),
                "chainId": w3.eth.chain_id,
            }
        )
        imzali = w3.eth.account.sign_transaction(islem, PRIVATE_KEY)
        tx = w3.eth.send_raw_transaction(imzali.raw_transaction)
    else:
        # Yerel Hardhat: hesaplar kilitli değil, düğüm imzalıyor.
        tx = cagri.transact({"from": w3.eth.accounts[0]})

    makbuz = w3.eth.wait_for_transaction_receipt(tx, timeout=TIMEOUT)
    if makbuz["status"] != 1:
        raise RuntimeError(f"işlem başarısız: {tx.hex()}")

    return {
        "tx_hash": w3.to_hex(tx),
        "chain_id": w3.eth.chain_id,
        "contract": Web3.to_checksum_address(CONTRACT_ADDRESS),
        "block_number": makbuz["blockNumber"],
    }


async def capala(block_index: int, current_hash: str) -> dict:
    """
    Bloğun hash'ini kontrata yazar ve işlem bilgilerini döndürür.

    Hata durumunda istisna fırlatır; çağıran yakalayıp teslimatı
    iptal ETMEDEN devam ediyor (bkz. deliveries.py).
    """
    return await asyncio.to_thread(_capala_sync, block_index, current_hash)


def _zincirdeki_hash_sync(block_index: int) -> str | None:
    _, kontrat = _baglan()
    ham = kontrat.functions.hashOf(block_index).call()
    if not ham or ham == b"\x00" * 32:
        return None          # bu blok hiç çapalanmamış
    return ham.hex()


async def zincirdeki_hash(block_index: int) -> str | None:
    """Kontratta o blok için yazılı hash; çapalanmamışsa None."""
    return await asyncio.to_thread(_zincirdeki_hash_sync, block_index)


async def dogrula(block_index: int, current_hash: str) -> bool | None:
    """
    Veritabanındaki hash ile zincirdeki hash aynı mı?

    True  : uyuşuyor
    False : UYUŞMUYOR - kayıt değiştirilmiş
    None  : bu blok çapalanmamış, hüküm verilemez

    Üç durumu ayırmak önemli: çapasız bir bloğu "bozuk" diye göstermek
    yanlış alarm olur, "geçerli" diye göstermek ise gerçek bir sorunu
    gizler.
    """
    zincirde = await zincirdeki_hash(block_index)
    if zincirde is None:
        return None
    return zincirde.lower().removeprefix("0x") == current_hash.strip().lower()


def _bilgi_sync() -> dict:
    w3, kontrat = _baglan()
    return {
        "chain_id": w3.eth.chain_id,
        "contract": Web3.to_checksum_address(CONTRACT_ADDRESS),
        "anchor_count": kontrat.functions.anchorCount().call(),
        "rpc": RPC_URL,
    }


async def bilgi() -> dict:
    """Panelde gösterilecek bağlantı bilgisi: hangi ağ, hangi kontrat."""
    return await asyncio.to_thread(_bilgi_sync)
