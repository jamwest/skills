# Review asks: what to fix, take, decline or ignore

Both sides of a review use this file. `/pr-review` uses it to label the comments it writes. `/pr-rework` uses it to sort the comments it receives. One table on both sides means a reviewer asks for what an author would take.

## The classes

| Class | What it is | What the author does |
|---|---|---|
| **Blocking** | Wrong behaviour. A doc, comment or PR description that says something false. A bug fix with no test that fails on the old code. A security or data problem. | Always fix, in this PR. |
| **Take it** | Cheap (minutes, not hours). Inside the files the PR already touches. Makes the code clearer or better tested. **And** it passes the test below: without it, something likely or silent goes wrong. Correct and cheap is not enough. | Fix in this PR. |
| **Decline** | Any non-blocking ask that fails the test below: the failure is rare, already caught by a gate, or loud when it happens. Often a new mechanism (a script, an abstraction, a pipeline step, a new check), but also a small test or some hardening. | Reply with the reasons (below). No change. |
| **Follow-up ticket** | Worth doing, but outside this PR's ticket, and you would really schedule it. | Create the ticket, reply with its key. If you would not schedule it, it is a decline. |
| **Nit** | Wording, naming or style that changes nothing a user or the next developer sees. | Take it if it is trivial. Otherwise ignore it, with no discussion. |

A claim in a review comment is a claim, not a fact. Automated reviewers and people both get things wrong, and a comment can cite a doc or PR line as support, not as a defect. Check the claim against the code before you sort it. A refuted claim gets a reply with the evidence, not a change.

## The test for anything that is not blocking

Ask three questions:

1. **How often does it happen?** Every request, every deploy, or a few times a year?
2. **How would we notice?** A test, a gate (a trial, a go-live check, a pipeline step), an error a user reports at once, or nothing at all?
3. **What does fixing it later cost, compared with guarding against it now?** Count the upkeep of the guard, not only the time to write it.

Rare, noticed by an existing gate, and cheap to fix later means decline. Frequent, silent, or expensive later means take it or ticket it.

Start from decline when the reviewer says there is no impact today, or when an existing test or a planned check already catches the failure. A confirmed claim is not a reason to take it: "no test covers this line" can be true and still not be worth a test.

Two examples from one PR, both confirmed, both cheap:

- **Take it:** no test pins a one-line setting. A wrong value would silently replace what the user has on screen, and nobody would know why. One assertion fixes it.
- **Decline:** a customer name is not escaped in the page title. The names are fixed values in the repo, one is added a few times a year, and none has a character that breaks it.

## Writing a decline

Write it for the reviewer, in short sentences with no idioms. Say what is right about the comment first, then answer the three questions, then name the better fix if the problem ever matters. Example:

> I am not adding the post-deploy cross-check. You found a real problem: the same facts live in four places, and a mismatch fails silently. But I don't think the script pays for itself:
>
> - **It is rare, and we make the change.** These values change only when we add a customer or a portal, a few times a year.
> - **We already check it by hand.** The clinic trial and the go-live check click Open app, which shows the same mismatch.
> - **It costs more than it saves.** It is a new script in the infra pipeline that someone has to keep in step with the formats it reads.
>
> If the duplication starts to cause problems, I would fix the cause instead: one source of truth, with infra values built from the customer config.

## For reviewers

Mark a comment **blocking** only when its class is Blocking. Before you post any non-blocking ask, apply the test above. If it would be declined, keep it for the summary instead of posting it.
