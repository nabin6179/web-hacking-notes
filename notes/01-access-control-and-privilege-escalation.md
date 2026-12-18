# Access Control Vulnerabilities & Privilege Escalation

Web penetration testing notes in plain language: what each bug is, a real example, how to test it, and how to fix it.

> **Legal note:** Only test systems you own or have written permission to test (your own lab, PortSwigger Web Security Academy, HackTheBox, TryHackMe, or in-scope bug bounty programs).

## Table of contents

1. [What is access control?](#1-what-is-access-control)
2. [Types of failures](#2-types-of-access-control-failures)
3. [IDOR](#3-idor-insecure-direct-object-reference)
4. [Hidden admin pages (forced browsing)](#4-missing-function-level-access-control-forced-browsing)
5. [Parameter tampering & mass assignment](#5-parameter-tampering-and-mass-assignment)
6. [Method, path and header bypasses](#6-http-method-path-and-header-bypasses)
7. [Privilege escalation](#7-privilege-escalation)
8. [Multi-step and business logic flaws](#8-multi-step-and-business-logic-flaws)
9. [Modern privesc: JWT, CORS, race conditions](#9-modern-web-privesc-jwt-cors-and-race-conditions)
10. [How to test (methodology)](#10-how-to-test-methodology)
11. [Prevention checklist](#11-prevention-checklist)
12. [Cheat sheet](#12-quick-revision-cheat-sheet)
13. [Practice labs & references](#13-practice-labs--references)

---

## 1. What is access control?

Three terms that are often mixed up:

| Term | Question it answers | Example |
|---|---|---|
| **Authentication** | Who are you? | Login, password, MFA |
| **Session management** | Remembering who you are between requests | Cookie, token |
| **Access control (authorization)** | What are you allowed to do? | Can this user open `/admin`? |

Access control is **broken** when the server lets someone do something their account should not be allowed to do.

**Analogy:** In a hotel, your key card proves who you are (authentication), but access control decides whether it opens *only your room* or *every room*.

OWASP ranks **Broken Access Control** as the **#1 web application risk (A01:2021)**.

**Golden rule:** *Authenticate once, authorize every time.*

---

## 2. Types of access control failures

| Type | Meaning | Example |
|---|---|---|
| **Vertical** | A normal user reaches functions for a higher role | User opens the admin panel |
| **Horizontal** | A user reaches another user's data at the same level | Alice reads Bob's invoice |
| **Context-dependent** | Action allowed, but not *at this moment or state* | Editing an order after it shipped |

![Vertical vs horizontal privilege escalation](../images/01-vertical-vs-horizontal.png)

### Access control models (quick theory)

| Model | Idea | Example |
|---|---|---|
| RBAC | Permissions come from a role | "Support staff can view tickets" |
| ABAC | Rules based on attributes | "Doctors see patients in their own hospital" |
| DAC | The owner decides who gets access | Sharing a Google Doc |
| MAC | System policy decides, owner cannot override | Government classification levels |

---

## 3. IDOR (Insecure Direct Object Reference)

The app puts an identifier in the request and **trusts it without checking ownership**. The attacker just changes the value.

```http
GET /invoice?id=101   # your invoice
GET /invoice?id=102   # someone else's invoice, and the server returns it
```

![How IDOR works](../images/02-idor-flow.png)

**Where to look for IDs:** URL parameters, REST paths (`/api/users/55`), JSON bodies (`"user_id": 55`), hidden form fields, file names (`/files/report_55.pdf`), cookies.

**Real-world examples**

- **First American Financial (2019):** document links used sequential numbers; changing the number showed other customers' files without login. Reports put the exposure at roughly 885 million records.
- **Parler (2021):** sequential post IDs let researchers download large amounts of public and deleted content.

**Fix:** on every request, verify `current_user == object.owner`. Use unpredictable IDs (UUIDs) as an extra layer, never as the only layer.

---

## 4. Missing function-level access control (forced browsing)

Admin features exist at a URL like `/admin`, but the only protection is that the link is not shown to normal users. This is *security by obscurity* and it fails:

- Attackers guess common paths (`/admin`, `/dashboard`, `/admin-delete`).
- Paths leak in `robots.txt`, JavaScript files, and error messages.
- Typing the URL directly (**forced browsing**) works because the server never checks the role.

(See technique **2. Forced Browsing** in the image in section 6.)

**Real-world example:** **Optus (Australia, 2022).** An internet-facing API did not require authentication, and attackers pulled personal details of millions of customers by iterating customer IDs.

**Fix:** deny by default. Every admin route checks the user's role **on the server**, not in the browser.

---

## 5. Parameter tampering and mass assignment

The app stores a role or privilege in something the user controls: a cookie, a hidden field, or a JSON property.

```http
Cookie: admin=false          ->  change to admin=true

POST /profile
{"name":"Nabin"}             ->  add  "role":"admin"
```

**Mass assignment:** the framework automatically binds *every* incoming field to the user object, so extra fields the developer never intended (like `role`, `isAdmin`, `balance`) get saved.

**Real-world example:** **GitHub (2012).** A researcher abused mass assignment in Rails to add his own SSH key to a major organization's repository, publicly proving the flaw. GitHub fixed it quickly.

**Fix:** keep roles on the server only. Accept an **allow-list** of fields (name, email) and ignore everything else.

---

## 6. HTTP method, path and header bypasses

![4 common access control bypass techniques](../images/03-bypass-techniques.png)

| # | Technique | What happens | Defense |
|---|---|---|---|
| 1 | **Parameter tampering** | Edit `role: user` to `role: admin` in a cookie or JSON | Never trust client-side role data |
| 2 | **Forced browsing** | Hidden button, but the URL (`/admin-delete`) is found in JS and opened directly | Check role on the endpoint |
| 3 | **HTTP method bypass** | `POST /admin/promote` is blocked, but `GET` or `PUT` on the same path is allowed | Apply rules to **all** methods |
| 4 | **Header spoofing** | Front-end proxy blocks `/admin`, but `X-Original-URL: /admin` is honored by the back end | Disable override headers, check inside the app |

**More tricks to try**

- Path variations: `/ADMIN`, `/admin/`, `/admin/.`, `/admin%2f`, `//admin`
- `Referer`-based checks: the header is attacker-controlled
- Older API versions: `/v1/` may be less protected than `/v2/`

---

## 7. Privilege escalation

Privilege escalation means **gaining more rights than you were given**. On the web it is the *result* of the bugs above.

| Kind | Meaning | Example |
|---|---|---|
| Horizontal | Same level, another user's data | IDOR on `/invoice?id=` |
| Vertical | User becomes admin | Hidden admin page, `role=admin` |
| Horizontal to vertical | Access another user who is an admin, then use their power | IDOR exposes the admin's profile, which lets you reset their password |

**Chain thinking:** small flaws chain together. In a bug bounty report, show the *full chain*; impact decides severity.

```
Your account --(IDOR)--> Admin's account --(reset password)--> Full takeover
```

---

## 8. Multi-step and business logic flaws

A process has steps (choose item, check user, pay, confirm), but only the early steps check permissions. The attacker jumps straight to the last step.

```
1 Choose item -> 2 Check user -> 3 Pay -> 4 Confirm order
                      attacker sends request directly to step 4
```

**Fix:** every step re-verifies the full state (user, role, payment status). Never assume earlier steps happened.

---

## 9. Modern web privesc: JWT, CORS and race conditions

![JWT tampering, CORS misconfiguration, race conditions](../images/04-jwt-cors-race.png)

### 9.1 JWT tampering

A JSON Web Token has three parts: **Header . Payload . Signature**. The payload often holds the role (`"role":"user"`).

| Attack | Idea |
|---|---|
| `alg: none` | Change the header to `none`, edit the role to `admin`, drop the signature. Works if the server skips verification. |
| Weak secret | Brute-force an HS256 secret offline (for example with `hashcat`), then sign your own tokens. |
| Algorithm confusion | Change RS256 to HS256 and sign with the server's *public* key as if it were a secret. |
| `kid` / `jku` injection | Make the server load an attacker-controlled key. |

**Fix:** always verify the signature, pin the allowed algorithm on the server, use strong secrets, and never read the role from an unverified token.

### 9.2 CORS misconfiguration

CORS controls which other websites may read responses from your API in a victim's browser.

- Dangerous setup: the server **reflects any `Origin`** and sends `Access-Control-Allow-Credentials: true`. A page on `evil.com` can then read the victim's private data using their logged-in session.
- Correction to the diagram above: browsers **reject** the literal combination `Allow-Origin: *` with credentials. The real-world bug is usually the server *echoing back the attacker's origin* (or trusting `null` or sloppy regex-matched subdomains).

**Fix:** keep a strict allow-list of trusted origins, never reflect arbitrary origins, and avoid `Allow-Credentials: true` unless needed.

### 9.3 Race condition (TOCTOU: Time-of-Check to Time-of-Use)

The server checks a condition (balance, coupon unused), then updates it a moment later. Two simultaneous requests both pass the check.

```
Balance = $100
Request A: check ($100 ok) ----\
Request B: check ($100 ok) -----+--> both withdraw $100 --> balance -$100
```

**Typical targets:** withdrawals, coupon or gift-card redemption, "one vote per user", invite limits, rate limits.

**Test with:** Burp Repeater "send group in parallel", Turbo Intruder.

**Fix:** use database transactions and row locks, atomic updates (`UPDATE ... WHERE balance >= 100`), and idempotency keys.

---

## 10. How to test (methodology)

1. Create **two accounts** of the same role (A, B), and one higher role if possible.
2. As A, collect requests that carry IDs, names, emails, or roles.
3. Replay them using **B's session**. If A's data comes back: **horizontal** bug.
4. Replay admin requests using a **normal user's session**. If it works: **vertical** bug.
5. Try other HTTP methods, add `role`/`isAdmin` fields, change `user_id` in JSON bodies, test old API versions.
6. Test **logged-out** access: remove the cookie and resend.
7. Decode JWTs (jwt.io or Burp JWT Editor) and test tampering.
8. Send parallel requests for limit-based actions.

```
Account B asks for Account A's object
Expected: 403 Forbidden     Bug if: 200 OK with A's data
```

**Tools:** Burp Suite (Repeater, Autorize, JWT Editor, Turbo Intruder), browser DevTools, `ffuf` or `gobuster` for hidden paths, `hashcat` for JWT secrets.

---

## 11. Prevention checklist

- [ ] **Deny by default**: access is blocked unless a rule allows it
- [ ] **Check on the server, every request**: never rely on hidden buttons, cookies, or client-side checks
- [ ] **Check object ownership**, not just the role
- [ ] **One central access-control component** used by every endpoint
- [ ] **Allow-list input fields** to stop mass assignment
- [ ] **Verify JWT signatures** and pin algorithms
- [ ] **Strict CORS allow-list**
- [ ] **Atomic operations / locks** for limit-based actions
- [ ] **Log and alert** on access failures; rate-limit ID enumeration
- [ ] **Automated tests**: user B must get `403` on user A's objects

---

## 12. Quick revision cheat sheet

| Bug | Attacker move | Impact | Fix |
|---|---|---|---|
| IDOR | Change `id=` | Read or edit others' data | Ownership check |
| Hidden admin page | Type the URL | Admin functions | Role check on route |
| Parameter tampering | Edit cookie or field | Self-promote to admin | Server-side roles |
| Mass assignment | Add extra JSON field | Role or flag changed | Field allow-list |
| Method / path / header bypass | Switch verb, case, header | Skip front rule | Check inside the app |
| Multi-step skip | Call final step directly | Skip payment or approval | Re-verify each step |
| JWT tampering | `alg:none`, weak secret | Become admin | Verify signature, pin alg |
| CORS misconfig | Evil site reads API | Data theft | Strict origin allow-list |
| Race condition | Parallel requests | Double spend, limit bypass | Transactions, locks |

---

## 13. Practice labs & references

- [PortSwigger Web Security Academy: Access control](https://portswigger.net/web-security/access-control) (free labs)
- [PortSwigger: JWT attacks](https://portswigger.net/web-security/jwt), [CORS](https://portswigger.net/web-security/cors), [Race conditions](https://portswigger.net/web-security/race-conditions)
- [OWASP Top 10: A01 Broken Access Control](https://owasp.org/Top10/A01_2021-Broken_Access_Control/)
- [OWASP Web Security Testing Guide](https://owasp.org/www-project-web-security-testing-guide/)
- [OWASP Juice Shop](https://owasp.org/www-project-juice-shop/) (deliberately vulnerable app)
- TryHackMe: *OWASP Top 10* and *IDOR* rooms; HackTheBox Academy web modules

---

*Notes for educational use. Real-world incident figures are summarized from public reports; verify details before citing.*
