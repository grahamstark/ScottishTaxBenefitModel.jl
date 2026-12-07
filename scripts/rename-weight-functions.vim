" use like: use like vim -e [file] < rename-weight-functions.vim

1,$s/constrained_chi_square/bounded_chi_square/g
1,$s/d_and_s_constrained/bounded_raking/g
1,$s/d_and_s_type_a/hellinger
1,$s/d_and_s_type_b/empirical_likelihood/g

:write
:quit 

