# Conversation data contract

UI-04 uses the existing app and API contract. No API schema, server implementation, retrieval, prompt, fixtures, generation provider or writing to a production database changed.

1. The composer checks for non-empty text, an authorized scope and an idle dispatcher. The scope is one exact book revision and one chapter. The draft remains in the current learner's in-memory controller.
2. The repository creates or reuses a tutor session. A logical attempt keeps its existing idempotency keys and cursor. Stop cancels the client subscription. The cancellation disclosure distinguishes stopping before dispatch, possible acceptance and known acceptance.
3. A status event supplies a stage. Draft text is eligible for display only for a synthetic source scope, with an unchecked-draft label. External content is presented after the authorized terminal payload. The app uses the original stream for completion and the original replay path for revalidation.
4. Status `grounded` or `partial` with claims uses the editorial answer. The client renders the supplied claim text, including Unicode mathematics and newlines, and displays the supplied limitations. The abstention keeps the existing language about insufficient coverage and describes the attempted chapter only while it still matches the visible context.
5. Try again reuses the failed attempt. Follow-up uses the composer for a new question within the selected scope. There is no new multi-turn transcript, speculative answer schema or parsing of uncited prose into grounded sections.

The bundled tutor answers only prepared questions supported by the selected chapter. It identifies itself as a demonstration. The same fixture includes an intentional question outside the book's coverage. The Teacher offers samples only in a chapter with a supported prepared answer. API mode continues to use the existing API repository. The future OpenAI API provider remains backend-only under the project's approved scope and spend controls.
