# JP's RENT CODE

Review of PR #119: local private-renter rent scaling (Juan-Pedro)

What it does: when a council-level run is on and the new do_local_rent_scaling setting is set, private renters' rents are scaled so that each council's average rent, by bedroom band, follows the pattern in the Scottish Government's Private Sector Rent statistics (PSR). It also adds a script that builds the scaling factors, a 2026/27 council-run script and tests.

Overall: the core design is good. The factor is the PSR ratio × (model Scotland average rent ÷ model council average rent), with the council average taken using council weights. That means differences in household mix already captured by the council reweighting aren't counted twice, and the unit test checks exactly that. A missing council or bedroom band raises an error rather than silently using 1.0. The setting is off by default, so normal runs are unchanged. The new data files are public Scottish Government statistics, so there's no licensing problem with them being on GitHub.

Should change before merging

1. The PR includes unrelated, unfinished work. The branch is Juan-Pedro's fork's master, so it also carries his January commit "WIP: SFCBehavioural changes (not final)". That commit replaces the working example and argument descriptions in the calc_behavioural_response docstring with "??" placeholders and adds a FIXME block. Best moved to a separate branch, with this PR rebuilt from a feature branch.
2. The East Renfrewshire change won't reach the model's housing benefit calculation. He moved East Renfrewshire to the Greater Glasgow rent area (BRMA) in data/local/la_to_brma_approx_mappings.csv. But the model reads that mapping from the augdata artifact (LocalLevelCalculations.jl:54). Every copy of augdata here, including the installed one, still has Renfrewshire/Inverclyde.
   - The result: East Renfrewshire renters' rents get scaled up to Glasgow levels (relativity about 1.19 for 2-bed, against 0.75 for Renfrewshire/Inverclyde), while their housing allowance caps (LHA) stay at the lower Renfrewshire/Inverclyde rates. That inflates rent shortfalls there.
   - The fix: either rebuild augdata with the new mapping, or keep the two consistent until you do.
   - It's also worth confirming which rent area is actually correct. I think Greater Glasgow covers most of East Renfrewshire, but I can't confirm that from here.

Worth discussing with him

3. Rent areas aren't councils. Edinburgh, East Lothian and Midlothian all share the Lothian figure (1.42 for 2-bed). That probably understates Edinburgh and overstates the other two; the same applies to the other shared areas (Ayrshires, Forth Valley and so on). PSR publishes only by rent area, so this may be unavoidable, but it should be written down as a limitation.
4. Do the two sides of the ratio use the same kind of average? His script's comment says the Scotland row of the PSR data is weighted by housing stock. If the rent-area rows are plain averages of advertised rents, the ratio compares two different kinds of average. It's worth asking him to confirm.

Minor

5. The integration test leaves the model in council mode. It finishes with Edinburgh weights loaded, and it's included in runtests.jl before scottish_benefits_tests.jl and others. Unless those reinitialise, they'll run on council-weighted data. A FRSHouseholdGetter.restore() at the end of the test would fix it.
6. Changing the factors file mid-session has no effect. LOCAL_RENT_RELATIVITIES is loaded once and kept, so pointing the setting at a new file in the same session silently keeps the old numbers unless reset=true is passed. Remembering the filename and reloading when it changes would avoid that.
7. The small-sample fallback doesn't chain. In make-psr-la-rent-relativities.jl, a band with too few PSR records uses the next smaller band's value, even if that band is also below the threshold. The only fallback actually used is West Dunbartonshire 4-bed, whose 3-bed band has enough records, so nothing is wrong now. The script header also still describes averaging 2024 and 2025 for 2024/25, but the committed file uses 2026 alone.
8. The run script is labelled an untested sketch. I checked that the names it uses exist (LA_NAMES, full_results, bhc_net_income and so on), and they do. Its "gross income" includes housing benefit, which pushes rent-to-income ratios down for claimants.

I've only read the code; I haven't run the tests, and the integration test needs the FRS data. I haven't posted anything on GitHub. If you want, I can run local_rent_scaling_tests.jl against the local data, or draft these points as review comments for you to post.
