# Connecting the aeDae domains

These are the steps for pointing the five real domains at the Cloudflare Pages projects that
already serve the `pages.dev` previews. DNS values were read from public DNS on 2027-01-01.

Step 2 and the setup in step 6 were done for all five domains on 2027-01-01. The nameservers are
still at Namecheap, so nothing has changed for visitors or mail. Cloudflare deletes a free domain
that isn't switched over within 28 days, so finish step 4 by 2027-01-28. After that the domain has
to be added again and gets different nameservers.

## What's there now

All five domains use Namecheap's nameservers and the same settings, apart from the redirect address.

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

Do `aedae.live` first, all the way through, and check it for a day. Then do the other four, with
`aedae.tech` last.

### 1. Write down the email forwards (you, in Namecheap)

Domain List, Manage, Domain tab, Redirect Email. Copy every alias and where it goes, including any
catch-all. Take a screenshot of the Advanced DNS page too. These can't be seen from outside, and
anything missed here will bounce later. If a domain has no forwards, skip steps 3 and 5 for it.

### 2. Add the domain to Cloudflare (done)

All five are on the Free plan, waiting for the nameserver change. The Namecheap parking records were
left out. The mail and SPF records were copied as they are.

### 3. Get email ready

In Email Routing, add each destination inbox and click the link in the email Cloudflare sends to
it. Cloudflare won't forward to an inbox until that's done.

### 4. Change the nameservers (you, in Namecheap)

Domain List, Manage, Nameservers, Custom DNS. All five use the same two:

- `joaquin.ns.cloudflare.com`
- `lucy.ns.cloudflare.com`

It's often active within an hour but can take a day or two. Pick a quiet time, because mail can be
unreliable until step 5 is finished.

### 5. Turn on the new email forwarding straight away

As soon as Cloudflare says the domain is active:

1. Delete the five `eforward` mail records and the old SPF record. Email Routing won't turn on
   while they're there.
2. Turn on Email Routing, which adds its own mail, SPF and DKIM records.
3. Create a rule for every forward from step 1 immediately. Mail to an address with no rule is
   rejected and the sender doesn't try again.
4. Send a test to each address from an outside account.

If anything else sends mail as the domain, add its SPF entry to the new record. Keep only one SPF
record.

### 6. Connect the site (set up, finishes by itself)

Each bare domain is attached to its Pages project, `www` redirects to the bare domain and keeps the
path, and plain http goes to https. The certificate is issued after the nameservers change. If the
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

## Who does what

Steps 1 and 4 need your Namecheap login, and step 3 needs you to click the links in your inbox. The
rest can be done through the connected Cloudflare account once you approve it for a named domain.

## Sources

- [Cloudflare Pages custom domains](https://developers.cloudflare.com/pages/configuration/custom-domains/)
- [Moving to Cloudflare Email Routing](https://developers.cloudflare.com/email-service/configuration/domains/)
- [Namecheap free email forwarding](https://www.namecheap.com/support/knowledgebase/article.aspx/308)
