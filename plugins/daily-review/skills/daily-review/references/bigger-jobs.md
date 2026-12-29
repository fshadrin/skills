# Bigger jobs

Part of the daily-review skill. The method and the questions follow Addy Osmani, "Your Ambition is your Agent's Bottleneck" (2 December 2026).

An agent that only gets small jobs never shows what else it can do, and both the user and the model guess too low, because their sense of time comes from work done by hand. What limits a bigger job is rarely the building. It is checking the result, deciding about it, and dropping what isn't good.

## 1. Read little

The project's current plan or status page, its rules, and its list of open work. On GitHub, also the open pull requests and the latest test runs: which failed, why, and how long they took. Then the jobs AI could not finish (`stuck.md` in the folder `dr.sh status` names) and, where the project is set up, `dr.sh weekly`. If there is no plan, ask the user for the goal in one sentence.

## 2. Ask the plan these questions

Answer them for yourself, in full. Don't water the answers down to fit the current pace.

1. Building is now about ten times cheaper, but the user's time to review, their users' attention and the way decisions are made are the same. How would you rewrite the plan? What could be tried that isn't on it?
2. Divide each estimate by 30. With no estimates, take the slowest or most repeated step and how long it takes now. What would have to be true to hit that? Sort every answer:
   - **A real limit:** takes its time however fast the work goes (an outside approval, a waiting period, the user's own eye). Start it now, beside the work.
   - **An old habit:** a step that is there because building used to be slow. Question it. A step the user or the project's rules ask for is not a habit: name it, and leave the choice to the user.
   - **A missing check:** nothing could show whether the result is right. Build this first.
3. Which open question is cheaper to try than to discuss? Name the cheapest trial, what counts as success, and the day it is dropped if it doesn't get there.
4. A two-person team starts today with the newest AI tools and goes after the same people. Where would it begin, what would it leave out on purpose, and what do those people put up with today that it would remove? Which of that could be done here in two weeks, and what would stop it?
5. What should the project stop doing?

## 3. Choose one job

One, the most useful that the checks can carry. The records limit it: if fixes, or the times the user corrected Claude, went up in the last two weeks against the two before, if a failed test run often means no real fault, or a job like it is on the list of unfinished ones for `no-check`, the job to propose is the missing check.

- **The goal is big, its pieces are small.** Each piece can be built, checked and opened by itself. Many requirements in one build go with many repairs.
- **Done is written first,** as checks that pass or fail, and not by the one who builds. Then ask the builder: "What do you lack to check your own work?" and supply that before the build.
- **Looks, sound, words and play have no such check.** Make a few quick, different sketches first. What the user picks becomes the target to build to.
- **Money, private data, accounts, publishing and deleting** keep every approval they have today.
- A job that is already under way may be the one. Say what is done, and propose the part that is left.
- Everything that is kept has to be looked after. Say what the job adds to that.

### If the result is a number (speed, size, cost, share of errors found)

- Measure today's number first, with a command that can be run again. Write down the target, what must not get worse, and when to stop: a time, a cost, or two tries without gain.
- Ask for far more than looks likely: "At least 10 times faster. Small changes won't get there: ask why it works this way at all. Report honestly what you reach, and if it can't be done, what the limit is and what sets it." A smaller gain that holds is a good result.
- Never invent a reason to believe it is possible, such as "someone already did it". It is untrue, and it invites an answer that is too.
- Somebody other than the builder measures again and checks that nothing was lost. A number for one part is not the number for the whole: report both.

### If the request itself is thin

First ask what the user wants the result for, and what an expert in the field would ask before starting. Put only the questions that change the work to the user. Then write the request again.

## 4. Report on one page

In plain words, for someone who doesn't write code:

1. The job in one sentence, and what the user could open at the end.
2. Why this one, and what it leaves out.
3. What stands in the way, in the three groups. Leave out an empty one.
4. The checks to build first.
5. The first piece, and what would make you stop.
6. In one line each, at most two other jobs that lost.

Say which facts come from the project and which are guesses. A date from "divided by 30" is a question, never a promise: give none as a deadline. End with one question: start with the first piece, yes or no?

## 5. After the answer

Record a yes or a no with `dr.sh decision`, with the reason. After a yes, build in the project's usual way, by its own rules. If the job can't be finished, keep it with `dr.sh stuck` and the reason.
