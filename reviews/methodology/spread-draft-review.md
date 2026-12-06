# Spread research draft review

Five independent agent reviewers assessed the draft on December 5, 2026. Each kept their original rubric for the second review. The scores assess research and implementation quality. Forecast accuracy and simulated betting returns are reported separately in the [experiment](../../docs/experiments/SPREAD_DRAFT.md).

| Review perspective | Initial | Revised | Finding |
|---|---:|---:|---|
| Quantitative forecasting | 81 | 94 | Verified the input manifest and reproduced all three comparisons. Including all 204 eligible games corrected the selection problem. Resampling game dates can understate uncertainty when a pricing regime lasts several days. |
| Sportsbook trading and pricing | 82 | 90 | Independently repriced all 204 later games and confirmed the 22.557-unit simulated loss. Both side-specific payouts now survive capture when another book supplies the main line. Historical execution remains unknown. |
| Basketball analytics | 84 | 93 | Confirmed the rating experiment used prior dates. On short handicaps the standalone moneyline estimate did better than the full blend. The Team forecast and betting markets carry the basketball information in this draft. |
| Applied machine learning and operations | 84 | 93 | Reproduced the saved development and replay results. The independent prospective cohort counts eligible games without DARKO. Checksums detect revised upstream data but cannot recover a missing original. |
| Research methods and betting evaluation | 82 | 94 | Confirmed the concentration of the early gain, historical payouts and four prospective baselines. Called out the distinction between an unplaced selection and a refunded stake. |
| **Average** | **82.6** | **92.8** | |

The second review led to three final changes. The preview now shows the chosen side’s spread payout when the live source supplies it. The handicap breakdown distinguishes the whole draft from the standalone conversion. Settlement now records an exact model/book agreement as no pick even if the final margin matches the handicap. Replaying both historical periods after the settlement change produced identical results.

The fixed one-hour comparison needs 300 eligible future finals. At release, the production query returned one graded game in the original trial and none in the new cohort. The reviews do not establish a forecasting or betting advantage.
