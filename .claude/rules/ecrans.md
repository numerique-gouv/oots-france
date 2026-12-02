---
paths:
  - "**/app/views/**"
  - "**/app/components/**"
  - "**/app/assets/stylesheets/**"
  - "**/.claude/captures/**/*.html"
---

# A new screen is built from the screens that already exist

The user has worked the design of this application's cards and pages, and judges a new screen against them before anything else. A screen drawn from scratch is refused as a whole, however good it is on its own — on 2026-12-02 twice: the mockup of the card a service provider embeds (« *On a travaillé ces designs, reprends les.* »), and the declaration console of OOTS-332 (« *reprends le design des cartes de /admin/common_services/countries/FR/procedures et …/requirements* »). This holds for a template under `app/` and for a mockup under `.claude/captures/` alike.

- **Take the existing component before writing a block.** Find the screen that already shows something of the same kind, and reuse its component, its markup and its stylesheet:

  | To show | Start from |
  | --- | --- |
  | a requirement, the document that satisfies it, the state of a request | `DemoRequirementCardComponent` and `DemoRequestZoneComponent`, the cards of the demonstration procedure |
  | a list of directory objects, each with its action | the `CardComponent` cards of `app/views/admin/common_services/countries/` — `requirements`, `procedures` |
  | anything else | the [DSFR](https://www.systeme-de-design.gouv.fr/) component, as `app/views/layouts/application.html.erb` loads it |

  A new component is justified in one sentence: what none of these could show.
- **Every element serves its reader, or goes.** Each of these was cut by the user on 2026-12-02: a sentence that repeats the page title, a piece of information the reader cannot act on (the single access point France has), a confirmation step between a choice and its button, a sub-menu under the title that duplicates the page's own links, a button promising what the application cannot do (« *Me le rappeler* », when nothing can contact the user again), an explanation where the label suffices. Before keeping an element, name whom it serves and what it does.
