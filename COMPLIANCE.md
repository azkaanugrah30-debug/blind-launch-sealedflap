# HackQuest Compliance Checklist — BNB Privacy Hackathon, Flap Track

Checked 16 Dec 2026 against the official BNB Chain announcement
(https://www.bnbchain.org/en/blog/introducing-the-bnb-chain-privacy-hackathon-with-65-000-in-base-prizes)
and the Flap track brief/judging criteria shown on HackQuest. The full
HackQuest event page is behind its app UI; anything only visible after login
must be re-checked by Azka on the submission form before submitting.

## Event facts (official)
- Online, 15 Dec 2026 12:00 UTC – **15 Jan 2027 23:59 UTC** (submission close).
- Judging ends 22 Jan 2027 23:59 UTC; finalist demos/winners after.
- Flap track: "Privacy-Powered Token Launches", $5,000. Combine Flap's
  programmable token launch infrastructure with privacy technology;
  confidential auctions are an explicitly suggested direction.
- Register on HackQuest, choose a track, submit: **codebase link, app
  website, X post introducing the product, video pitch**.

## Submission package
- [x] Registered on HackQuest (Azka, 16 Dec 2026)
- [x] Codebase public: https://github.com/azkaanugrah30-debug/blind-launch-sealedflap
- [x] App website live: https://azkaanugrah30-debug.github.io/blind-launch-sealedflap/
- [ ] X post introducing the product — draft ready in X-POST.md, NOT posted yet
- [ ] Video pitch — motion-graphic video in production; must be uploaded
      (YouTube/X) and linked before submitting
- [ ] Submission form filled on HackQuest before 15 Jan 2027 23:59 UTC
      (= 16 Jan 2027 06:59 WIB) — do not wait for the last day

## Flap judging criteria
- [x] Flap Pool Launch integration: adapter built on the official Portal ABI
      (`launchTaxTokenV2`, Portal 0x000042108465206185A077Edc3F3fd2b49060000),
      documented in docs/FLAP-INTEGRATION.md. Honest limit: adapter not yet a
      recorded Launcher; mainnet creation needs Flap audit/enabling.
- [x] Privacy design explained: sealed bid amounts (commit–reveal),
      uniform deposit, what stays visible, how anyone verifies.
- [x] Originality & utility: confidential uniform-price auction for launches.
- [x] Working prototype end-to-end: browser demo + wallet mode + contracts
      live on BNB Chain Testnet (chain 97), factory
      0x907D34E7B5747847a529fc55717b857099caB8dA.

## Originality / disqualification guards
- [x] Built during the hackathon window (started 16 Dec 2026, after the
      15 Dec 12:00 UTC opening); commit history shows the build.
- [x] Original code; Flap example repos used only as ABI reference, credited
      in docs/FLAP-INTEGRATION.md. No copied project submitted elsewhere.
- [x] No false claims: bid confidentiality, NOT anonymity; testnet demo,
      mainnet limits stated. No invented addresses/ABIs.
- [x] One track only (Flap). Do not submit the same project to another track
      unless HackQuest rules explicitly allow it — re-check on the form.
- [ ] Team/member info on HackQuest matches reality (Azka to confirm).
- [ ] Eligibility (age/region/sanctions/KYC for prizes) — Azka to confirm
      on HackQuest; not stated in the public announcement.
- [ ] Any form-only requirements (tags, track selection, wallet for prizes,
      demo video length/host) — Azka to screenshot the form if unsure.

## Before pressing submit
1. Post the X introduction, paste its link.
2. Upload the pitch video, paste its link.
3. Open website + repo in a private window: both load, demo completes,
   results panel visible.
4. Re-read the form's rules checkbox text; confirm track = Flap.
5. Submit at least a day early; screenshot the confirmation.
