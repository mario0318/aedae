# Connecting the aeDae domains

All five domains were moved to Cloudflare on 2027-01-01 and serve their sites from the Cloudflare
Pages projects. Namecheap showed no email forwards on any of them, so steps 3 and 5 were skipped and
email forwarding is not set up. The old `eforward` mail records are still in Cloudflare and don't do
anything useful. To start using email on a domain, follow steps 3 and 5.

All five are verified in Google Search Console through a `google-site-verification` TXT record on each
domain. Keep those records, or Google drops the verification.

The rest of this page is how it was done and how to go back.

## What was there before

All five domains used Namecheap's nameservers and the same settings, apart from the redirect address.

| Domain | Redirect address (A record) | Pages project |
| --- | --- | --- |
| aedae.tech | 162.255.119.79 | aedae-tech |
| aedae.world | 192.64.119.84 | aedae-world |
| aedae.life | 162.255.119.68 | aedae-life |
| aedae.live | 192.64.119.37 | aedae-live |
| aedae.online | 162.255.119.36 | aedae-online |

- Nameservers: `dns1.registrar-servers.com`, `dns2.registrar-servers.com`
- `www`: CNAME to `parkingpage.namecheap.com`
- Mail: `eforward1`, `eforward2` and `eforward3.registrar-servers.com` at priority 10, `eforward4` at 15, `eforward5` at 20
- SPF: `v=spf1 include:spf.efwd.registrar-servers.com ~all`
- No DNSSEC and no CAA records, so neither gets in the way

This only covers names that could be looked up from outside. Namecheap's Advanced DNS page is the
full list.

## Why the nameservers have to move

Cloudflare Pages only serves a bare domain like `aedae.tech` if the domain's nameservers are at
Cloudflare. Namecheap's free email forwarding only works on Namecheap's own nameservers. So the
move ends Namecheap forwarding, even if its mail records are copied across. Cloudflare Email
Routing does the same job and replaces it below.

The domains stay registered and renewed at Namecheap. Cloudflare's Free plan is enough.

## Steps

### 1. Write down the email forwards (done, there were none)

Domain List, Manage, Domain tab, Redirect Email. Copy every alias and where it goes, including any
catch-all. Take a screenshot of the Advanced DNS page too. These can't be seen from outside, and
anything missed here will bounce later. If a domain has no forwards, skip steps 3 and 5 for it.

### 2. Add the domain to Cloudflare (done)

All five are on the Free plan. The Namecheap parking records for the bare domain and `www` were left
out, and step 6 replaces them. The mail and SPF records were copied as they are.

### 3. Get email ready (skipped)

In Email Routing, add each destination inbox and click the link in the email Cloudflare sends to
it. Cloudflare won't forward to an inbox until that's done.

### 4. Change the nameservers (done)

Domain List, Manage, Nameservers, Custom DNS. All five use the same two:

- `joaquin.ns.cloudflare.com`
- `lucy.ns.cloudflare.com`

It's often active within an hour but can take a day or two. Pick a quiet time, because mail can be
unreliable until step 5 is finished.

### 5. Turn on the new email forwarding straight away (skipped)

As soon as Cloudflare says the domain is active:

1. Delete the five `eforward` mail records and the old SPF record. Email Routing won't turn on
   while they're there.
2. Turn on Email Routing, which adds its own mail, SPF and DKIM records.
3. Create a rule for every forward from step 1 immediately. Mail to an address with no rule is
   rejected and the sender doesn't try again.
4. Send a test to each address from an outside account.

If anything else sends mail as the domain, add its SPF entry to the new record. Keep only one SPF
record.

### 6. Connect the site (done)

Each domain has these two records, both proxied through Cloudflare:

- the bare domain, CNAME to its `pages.dev` address
- `www`, CNAME to the bare domain

The `www` record has to be there and proxied, or the redirect below never runs. Each bare domain is
attached to its Pages project, a redirect rule sends `www` to the bare domain and keeps the path, and
plain http goes to https. The certificate is issued after the nameservers change. If the
domain still says pending in the Pages project a few hours later, use its retry button.

### 7. Check it

- `https://<domain>/` loads with a valid certificate and the right site
- A made-up address returns a 404
- `/robots.txt` and `/sitemap.xml` name this domain
- The bare domain does not send `X-Robots-Tag: noindex`, and the `pages.dev` address still does
- `https://www.<domain>/` goes to the bare domain
- Every forward still arrives

After all five pass, add them to Google Search Console and submit each sitemap.

## Going back

Set the nameservers back to Namecheap BasicDNS and check its Advanced DNS page against the values
above, with Mail Settings on Email Forwarding. It takes as long as the move did. Once a browser has
loaded a site it will insist on https for that domain and its subdomains for a year, so Namecheap's
plain http redirects won't work for those visitors.

## Sources

- [Cloudflare Pages custom domains](https://developers.cloudflare.com/pages/configuration/custom-domains/)
- [Moving to Cloudflare Email Routing](https://developers.cloudflare.com/email-service/configuration/domains/)
- [Namecheap free email forwarding](https://www.namecheap.com/support/knowledgebase/article.aspx/308)
