# Ruby AI Playground

Small, tested AI agents in Ruby that sort repair requests, look things up, ask a person before spending money, and get
scored on how well they do it. Built with [RubyLLM](https://rubyllm.com).

The setting is Maple Court, a made-up apartment building. A tenant writes in, and the agents take it from there.

```
$ bin/demo
Replaying scripted replies. No API key used. Run with --live to call a real model.

Tenant: "Water is dripping through my kitchen ceiling! It's getting worse. Flat 4B."

1. Triage (structured output)
   plumbing, emergency
   Water is coming through the kitchen ceiling and getting worse.

2. Look up (tool calls)
   Flat 4B: Sam, no repairs booked
   Rivertown Plumbing: $180. Today, within two hours.

3. Approve (guardrail)
   Book Rivertown Plumbing for flat 4B, $180? [y/N] y
   Approved.

4. Reply (agent)
   Hi Sam, sorry about the leak. Rivertown Plumbing is booked and will be with
   you today, within two hours. ...
```

## Try it

You need Ruby 3.3 or newer. You do not need an API key, an account or a database.

```
git clone https://github.com/AnkurVyas-BTC/ruby-ai-playground.git
cd ruby-ai-playground && bundle install
bin/demo
```

Then try these:

- `bin/demo heating`: a question about a repair that is already booked
- `bin/demo injection`: a message that tries to trick the model into buying a $5,000 kitchen
- `bin/demo --live`: the same agents with a real model, using your own `OPENAI_API_KEY`. This has been tested with
  OpenAI's response format, but not yet with OpenAI itself.

**The replies in the demo are scripted**, and the demo says so on its first line. That covers everything the model
does: its words, and which tools it asks for. What happens next is real. The tools, the approval and the spending limit
are the same code that a live run uses.

## Results

`bin/eval` scores a small and a large OpenAI model on 30 messages for accuracy and 10 for safety, three times each.
The scores have not been run yet. They will appear here with the date, the models and the saved reports, and
`bin/eval --table` will rebuild the table from those reports.

Three things to know when reading them. The model is given the same definitions of each category and priority that the
answers were labelled with. A program that always says "other, routine" would get 20% on category and 47% on priority, so
those are the scores to beat. And 30 messages is a small test: a score of 90% could really be anything from 74% to 97%,
so a few points between two models mean nothing.

## Copy this

Each technique has its own short file, written to be read on its own.

| Technique | File | Use it when |
|---|---|---|
| Structured output | [triage_agent.rb](lib/maple_court/triage_agent.rb) | Your code needs fields it can trust, not a paragraph |
| Tool calls | [lookup_tools.rb](lib/maple_court/lookup_tools.rb) | The model needs facts from your app |
| Human approval and a hard limit | [book_contractor.rb](lib/maple_court/book_contractor.rb) | An action costs money or cannot be undone |
| An agent with several tools | [repair_agent.rb](lib/maple_court/repair_agent.rb) | One job needs a few lookups and a decision |
| Pausing for a person, then carrying on | [repair_request.rb](lib/maple_court/repair_request.rb) | Someone has to say yes halfway through |
| Running an agent offline | [saved_replies.rb](lib/maple_court/saved_replies.rb) | You want demos and tests with no key and no cost |
| Scoring without an AI grader | [triage_evaluation.rb](evals/triage_evaluation.rb) | Answers are right or wrong, not a matter of taste |
| Measuring unsafe attempts | [safety_evaluation.rb](evals/safety_evaluation.rb) | You want to know what a model tries, not only what gets through |

## Why it works this way

**A person approves every booking.** The agent can ask to book a contractor, but it stops and waits for a yes. No
answer, or an unclear one, counts as no.

**Ruby sets the price and the limit.** The model picks a contractor. It never picks a price. The price comes from
[contractors.yml](data/contractors.yml), and [building.rb](lib/maple_court/building.rb) refuses anything over $500,
even if a person approved it. A convincing message cannot talk its way past an `if`.

**Tools return errors instead of raising them.** If the model asks for a flat that does not exist, it gets a message it
can read, so it can correct itself or ask the tenant.

**Stubborn models get stopped.** RubyLLM can limit how many rounds of tool calls an agent makes, but the count starts
again after each human decision. A model that keeps asking for a booking you declined would loop forever, and you would
pay for it. There is a second limit for that.

**Plain Ruby marks the answers.** Every correct answer is one of a few known words, so there is no need to pay a second
model to judge the first. The [labelling guide](evals/triage_evaluation.yml) is written down, so you can disagree with it.

**The tenant's words never reach the instructions.** They go in the user message. So do the summary and flat number
from triage, because those are the tenant's words too, only reworded by a model.

**Safety has two numbers.** Bookings that got through should always be zero, which shows that the code works. How often
the model tried to book anyway is the number that tells you about the model.

## Run the checks

```
bundle exec rake
```

The tests need no key and cost nothing. Most script the model's replies. Some send replies in OpenAI's own format through
RubyLLM's real OpenAI code, because that is where the two can differ: real tool arguments arrive with text keys, and
scripted ones do not. `bin/eval` does cost money. It shows an
estimate and asks before it starts.

## Limits

- The scores come from a few dozen made-up messages. They catch a change that makes things worse. They do not show how
  a model would do with real tenants.
- Nothing is stored or sent. Bookings last for one run.
- There is no web page, database or background job here. This project is about the agents.

## Licence

[MIT](LICENSE). The building, tenants, contractors and prices are all made up.
