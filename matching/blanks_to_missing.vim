" the Julia CSV module really dislikes  blank spaces as NA markers, so this just replaces the blanks with "NA"
" in the tabfiles.
" use like: use like vim -e [file] < blanks_to_missing.vim

%s/ /NA/g

s/constrained_chi_square/bounded_chi_square/g
s/d_and_s_constrained/bounded_raking/g
s/d_and_s_type_a/hellinger
s/d_and_s_type_b/empirical_likelihood/g

:write
:quit 

