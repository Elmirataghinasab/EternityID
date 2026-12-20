# 🪪 EternityID

**Eternity Identification (EID)** is an ERC-721 **username NFT**: each token is a unique, case-insensitive name, like a domain name, for members of the **Eternity** ecosystem on **Polygon**. Built with **Foundry** and OpenZeppelin.

> 💼 **Client project.** I built the EID contract and its tests for a client. The Eternity contracts it connects to
> (the ETERNITY / ETERNAL tokens and the fan community) belong to the client and are **not included**: only the small
> interface EID needs is in `src/interfaces/`. The git history keeps my final delivered version
> (*"EID: final client version"*) and the improvements made afterwards.

---

## ✨ Features

- 🔤 **Unique usernames:** case-insensitive (`Alice` = `ALICE`), one NFT per name
- 💳 **Three ways to pay:** USDT, ETER or ET. Every payment is split 50/50 between the **DAO** and the **Q** contract
- ⭐ **Membership-gated:** only fans with an active subscription can buy, and their star level sets how many EIDs they may buy
- 🎁 **Free 3-letter EID** for Fan Pro members (once), and 3-letter names minted by the DAO
- 👛 **Owned-EID tracking:** `getEIDOwned(wallet)` stays correct across transfers
- 👑 **19% royalties (ERC-2981)** to the DAO on secondary sales
- 🧪 **44 tests:** 27 unit tests with mocks, plus **17 fork tests against the live Eternity contracts on Polygon**

---

## 💰 Pricing and limits

| Username length | Price | How to get it |
|---|---|---|
| 3 characters | free | `getFreeEID` (Fan Pro, once) or `mintByDao` |
| 4 | 8 ETER | `buy` |
| 5 | 6 ETER | `buy` |
| 6 | 4 ETER | `buy` |
| 7+ | 2 ETER | `buy` |

| Star level | 1 | 2 | 3 | 4 |
|---|---|---|---|---|
| EIDs a fan can buy | 2 | 4 | 8 | 16 |

**Payment options in `buy(username, option)`:**

| Option | Pays with | What happens |
|---|---|---|
| `0` | USDT | User pays the ETER price in USDT + 5.26%. EID buys ETER with it and splits the ETER between the DAO and Q |
| `1` | ETER | Price in ETER, split between the DAO and Q |
| `2` | ET | Price converted to ET. Half goes to the DAO, half is sold for ETER sent to Q |

---

## 🛠 Main functions

| Function | Who |
|---|---|
| `buy(username, paymentOption)` | fans with an active subscription |
| `getFreeEID(username)` | Fan Pro members, once, 3 characters |
| `mintByDao(username, user)` | DAO |
| `getEIDOwned(wallet)` / `getEIDInfoByTokenId(id)` / `usernameToUserAddress(name)` / `usernameExistsFor(name)` | anyone |
| `initEternityContracts(...)`, `updateBaseURI`, `updateContractURI`, `setRoyaltyInfo` | owner |

---

## 🚀 Getting started

Install [Foundry](https://book.getfoundry.sh/getting-started/installation), then:

```bash
git clone --recurse-submodules https://github.com/Elmirataghinasab/EternityID.git
cd EternityID
forge build
forge test
```

### 🌐 Fork tests (live Polygon contracts)

The fork tests whitelist EID in the real Eternity contracts and buy EIDs with real USDT, ETER and ET. They are pinned to
block 70,411,318 (April 2025), when the test wallets had active subscriptions, so they need an **archive** RPC:

```bash
POLYGON_RPC_URL=https://polygon.drpc.org forge test --match-path "test/fork/*" -vv
```

### 📦 Deploy

```bash
DAO_ADDRESS=<dao> Q_ADDRESS=<q> \
forge script script/EID.s.sol --rpc-url <POLYGON_RPC_URL> --account <keystore_name> --broadcast
```

After deploying, the Eternity contract owners must whitelist the new EID contract (`changeWhitelist` on the ETERNITY and ETERNAL
tokens, `changeAccess` on the fan community), as the fork tests do.

---

## 🔁 What changed after delivery

| Area | Delivered version | This version |
|---|---|---|
| Contract size | 24,771 bytes, **over the 24,576-byte deploy limit** (optimizer was off) | 16,069 bytes with the optimizer on |
| Fee receivers | DAO and Q hard-coded; Q was the placeholder `address(100)`, so half of every payment would be lost | All Eternity addresses, DAO and Q are constructor parameters (zero address rejected) |
| Switching contracts | `initEternityContracts` didn't approve the new generator, so USDT payments broke afterwards | USDT allowance moves to the new generator |
| Metadata URIs | `www.eter.to/...` (no scheme) | `https://www.eter.to/...` |
| Dependencies | Full copies of the client's contracts and a 2,000-line interface file | Small interface + mocks; OpenZeppelin `Strings` |
| Tests | Fork tests only, failing today because the test wallets' subscriptions expired | 27 unit tests + 17 fork tests pinned to April 2025, all passing |

## 📄 License

MIT for the EID contract and tests.

## ✨ Author

Built by [Elmira Taghinasab](https://github.com/Elmirataghinasab) for a client.
