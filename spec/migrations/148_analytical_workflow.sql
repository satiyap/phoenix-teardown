-- Analytical workflows retain common ownership and fencing without a per-question review.
ALTER TABLE workflow_executions DROP CONSTRAINT IF EXISTS workflow_executions_phase_check;
ALTER TABLE workflow_executions ADD CONSTRAINT workflow_executions_phase_check
    CHECK(phase IN ('queued','extracting','querying','review','publishing','finished'));
ALTER TABLE workflow_steps DROP CONSTRAINT IF EXISTS workflow_steps_operation_check;
ALTER TABLE workflow_steps ADD CONSTRAINT workflow_steps_operation_check
    CHECK(operation IN ('extract','read_tool','query','review','publish'));
