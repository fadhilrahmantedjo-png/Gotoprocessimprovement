-- =====================================================================
-- KYB Merchant Onboarding Process Improvement - SQL analysis (Fadhil Rahman)
-- Fictional e-wallet, synthetic data, Jun-Nov 2026. Dialect: SQLite.
-- Tables: kyb_applications (one row per submission attempt), complaints
-- =====================================================================

-- @@ K1 | Onboarding funnel by channel
-- Question: How many merchants pass automated checks, get approved first time, and end up approved after resubmission?
WITH first_attempt AS (
    SELECT * FROM kyb_applications WHERE attempt_no = 1
),
final AS (   -- latest attempt per merchant
    SELECT a.* FROM kyb_applications a
    WHERE a.attempt_no = (SELECT MAX(b.attempt_no) FROM kyb_applications b WHERE b.merchant_id = a.merchant_id)
),
by_channel AS (
    SELECT f.channel,
           COUNT(*)                                                  AS merchants_applied,
           SUM(CASE WHEN f.auto_check = 'Pass' THEN 1 ELSE 0 END)    AS passed_auto_check,
           SUM(CASE WHEN f.decision = 'Approved' THEN 1 ELSE 0 END)  AS approved_first_time,
           SUM(CASE WHEN fn.decision = 'Approved' THEN 1 ELSE 0 END) AS approved_final
    FROM first_attempt f JOIN final fn ON fn.merchant_id = f.merchant_id
    GROUP BY f.channel
    UNION ALL
    SELECT 'All channels', COUNT(*),
           SUM(CASE WHEN f.auto_check = 'Pass' THEN 1 ELSE 0 END),
           SUM(CASE WHEN f.decision = 'Approved' THEN 1 ELSE 0 END),
           SUM(CASE WHEN fn.decision = 'Approved' THEN 1 ELSE 0 END)
    FROM first_attempt f JOIN final fn ON fn.merchant_id = f.merchant_id
)
SELECT channel, merchants_applied, passed_auto_check, approved_first_time, approved_final,
       ROUND(1.0 * passed_auto_check   / merchants_applied, 3) AS auto_check_pass_rate,
       ROUND(1.0 * approved_first_time / merchants_applied, 3) AS first_time_approval_rate,
       ROUND(1.0 * approved_final      / merchants_applied, 3) AS final_approval_rate
FROM by_channel
ORDER BY CASE WHEN channel = 'All channels' THEN 1 ELSE 0 END, channel;

-- @@ K2 | Rejection reasons (Pareto)
-- Question: Which rejection reasons drive most rejections, and how much is fixable document quality?
WITH r AS (
    SELECT rejection_reason, COUNT(*) AS rejections
    FROM kyb_applications WHERE decision = 'Rejected'
    GROUP BY rejection_reason
)
SELECT rejection_reason, rejections,
       ROUND(1.0 * rejections / SUM(rejections) OVER (), 3) AS share,
       ROUND(1.0 * SUM(rejections) OVER (ORDER BY rejections DESC ROWS UNBOUNDED PRECEDING)
             / SUM(rejections) OVER (), 3)                   AS cumulative_share,
       CASE WHEN rejection_reason IN ('Fraud suspected', 'EDD documents not provided')
            THEN 'Control (keep)' ELSE 'Fixable at submission' END AS reason_type
FROM r
ORDER BY rejections DESC;

-- @@ K3 | Turnaround time and SLA by risk tier
-- Question: How long does verification take, and how often is the SLA missed for each risk tier?
WITH t AS (
    SELECT risk_tier,
           (julianday(decided_at) - julianday(submitted_at)) * 24 AS tat_hours,
           CASE risk_tier WHEN 'Low' THEN 24 WHEN 'Medium' THEN 48 ELSE 72 END AS sla_hours
    FROM kyb_applications
)
SELECT risk_tier, sla_hours,
       COUNT(*)                                                       AS applications,
       ROUND(AVG(tat_hours), 1)                                       AS avg_tat_hours,
       ROUND(1.0 * SUM(CASE WHEN tat_hours > sla_hours THEN 1 ELSE 0 END) / COUNT(*), 3) AS sla_breach_rate
FROM t
GROUP BY risk_tier, sla_hours
ORDER BY sla_hours;

-- @@ K4 | Resubmission loop: cost of rework
-- Question: How many merchants are rejected for fixable reasons, how many come back, and how many give up?
WITH first_rej AS (
    SELECT merchant_id FROM kyb_applications
    WHERE attempt_no = 1 AND decision = 'Rejected'
      AND rejection_reason NOT IN ('Fraud suspected', 'EDD documents not provided')
),
second AS (
    SELECT merchant_id, decision FROM kyb_applications WHERE attempt_no = 2
)
SELECT COUNT(f.merchant_id)                                              AS fixable_first_rejections,
       COUNT(s.merchant_id)                                              AS resubmitted,
       SUM(CASE WHEN s.decision = 'Approved' THEN 1 ELSE 0 END)          AS approved_on_resubmission,
       COUNT(f.merchant_id) - COUNT(s.merchant_id)                       AS gave_up,
       ROUND(1.0 * (COUNT(f.merchant_id) - COUNT(s.merchant_id)) / COUNT(f.merchant_id), 3) AS give_up_rate
FROM first_rej f LEFT JOIN second s ON s.merchant_id = f.merchant_id;

-- @@ K5 | Fraud patterns: shared ID numbers and address clusters
-- Question: Do applications that reuse an ID number or share an address cluster carry higher confirmed fraud?
WITH id_counts AS (
    SELECT id_number, COUNT(DISTINCT merchant_id) AS merchants_per_id FROM kyb_applications GROUP BY id_number
),
addr_counts AS (
    SELECT address_key, COUNT(DISTINCT merchant_id) AS merchants_per_addr FROM kyb_applications GROUP BY address_key
),
flagged AS (
    SELECT a.application_id, a.fraud_confirmed,
           CASE WHEN i.merchants_per_id > 1 THEN 'Shared ID number'
                WHEN d.merchants_per_addr > 2 THEN 'Address cluster (3+ merchants)'
                ELSE 'No pattern' END AS pattern
    FROM kyb_applications a
    JOIN id_counts i   ON i.id_number = a.id_number
    JOIN addr_counts d ON d.address_key = a.address_key
)
SELECT pattern, COUNT(*) AS applications, SUM(fraud_confirmed) AS confirmed_fraud,
       ROUND(1.0 * SUM(fraud_confirmed) / COUNT(*), 3) AS fraud_rate
FROM flagged
GROUP BY pattern
ORDER BY fraud_rate DESC;

-- @@ K6 | Complaint drivers
-- Question: What do merchants complain about, and how much higher is the complaint rate when the SLA is missed?
WITH last_app AS (
    SELECT a.merchant_id, a.risk_tier,
           (julianday(a.decided_at) - julianday(a.submitted_at)) * 24 AS tat_hours,
           CASE a.risk_tier WHEN 'Low' THEN 24 WHEN 'Medium' THEN 48 ELSE 72 END AS sla_hours
    FROM kyb_applications a WHERE a.attempt_no = 1
),
m AS (
    SELECT l.merchant_id, CASE WHEN l.tat_hours > l.sla_hours THEN 'SLA missed' ELSE 'Within SLA' END AS sla_status,
           EXISTS (SELECT 1 FROM complaints c WHERE c.merchant_id = l.merchant_id) AS complained
    FROM last_app l
)
SELECT 'Rate by SLA status' AS view, sla_status AS item, COUNT(*) AS merchants_or_complaints,
       ROUND(1.0 * SUM(complained) / COUNT(*), 3) AS complaint_rate_or_share
FROM m GROUP BY sla_status
UNION ALL
SELECT 'Complaint category', category, COUNT(*),
       ROUND(1.0 * COUNT(*) / (SELECT COUNT(*) FROM complaints), 3)
FROM complaints GROUP BY category
ORDER BY 1 DESC, 4 DESC;

-- @@ K7 | Review workload: who could skip manual review?
-- Question: Today every application goes to manual review. What share is low-risk, passes automated checks and has no fraud pattern, so it could be approved straight through?
WITH dup AS (
    SELECT id_number FROM kyb_applications GROUP BY id_number HAVING COUNT(DISTINCT merchant_id) > 1
)
SELECT risk_tier, auto_check,
       CASE WHEN id_number IN (SELECT id_number FROM dup) THEN 'Shared ID' ELSE 'No shared ID' END AS dedupe_flag,
       COUNT(*) AS applications,
       ROUND(1.0 * COUNT(*) / (SELECT COUNT(*) FROM kyb_applications), 3) AS share_of_applications,
       CASE WHEN risk_tier = 'Low' AND auto_check = 'Pass' AND id_number NOT IN (SELECT id_number FROM dup)
            THEN 'Straight-through eligible' ELSE 'Manual / EDD review' END AS to_be_path
FROM kyb_applications
GROUP BY risk_tier, auto_check, dedupe_flag
ORDER BY applications DESC;
