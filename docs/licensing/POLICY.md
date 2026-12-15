# CLAWD licensing architecture
**Proposal — not an effective relicensing.**

- Community layer: existing open-source components and separately designated SDKs/interfaces retain their applicable terms.
- Sovereign layer: eligible new original implementations may be designated under CSL-2.0 after documented rights clearance and express adoption; separate written commercial permissions are available from the actual rights holder.
- Private layer: keep trade secrets, sensitive implementation details, credentials, unreleased models and internal operations in access-controlled repositories. Do not publish assets merely because a restrictive license exists.
- External layer: preserve upstream licenses and notices. No blanket relicensing of dependencies, copied or adapted code, model weights, data, artwork, generated assets or historical contributions.

## Adoption gates
1. Record historical license terms and release revisions; preserve notices and valid prior grants.
2. Inventory every proposed covered component, including copyright holders, contribution history, upstream source and license compatibility.
3. Obtain rights-holder approvals and any required contributor permissions; isolate or exclude unresolved materials. Do not assert ownership based on repository administration.
4. Have qualified counsel review the license and CLA, including jurisdiction, patent policy, consumer/noncommercial boundaries, trademark and enforcement. Identify each legal licensor; do not assume project brands are legal entities.
5. Publish the final approved license and versioned scope manifest; update only cleared headers, README and package metadata. Keep existing grants intact. Configure explicit contributor assent before accepting covered contributions.
6. Independently review the release, including secret and provenance checks. Obtain explicit publication approval for private repositories.

GitHub public repositories can be viewed and forked under platform terms. A noncommercial restriction is source-available rather than OSI open source. Copyright does not monopolize ideas or independently written code; licensing is not copy protection. See https://opensource.org/osd and https://docs.github.com/en/site-policy/github-terms/github-terms-of-service.

## Commercial requests
Use an established private maintainer channel to identify the relevant licensor and agree written commercial terms. No commercial approval is implied by issue comments, access, a token, or a pull request.
