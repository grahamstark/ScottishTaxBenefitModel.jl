
#=
sheets 4,5 of: data/targets/jan-2027-updates/target-generation.ods
=#
const DEFAULT_TARGETS_SCOTLAND_2027_INC_INSTITUTIONAL = [
    
    1394448	,	#	1	M- Total in employment- aged 16 from nomis summary + rescaled for popn projection 23-24
    86315	,	#	2	M- Total unemployed- aged 16+
    1363537	,	#	3	F- Total in employment- aged 16+
    50721	,	#	4	F- Total unemployed- aged 16+
    359753	,	#	5	private rented+rent free
    306040	,	#	6	housing association
    322526	,	#	7	las etc rented
    123049	,	#	8	M – 0 – 4 HOUSEHOLD ONLY
    133731	,	#	9	5 - 9
    182680	,	#	10	10 – 15
    132269	,	#	11	16 - 19
    177671	,	#	12	20 - 24
    184580	,	#	13	25 - 29
    176226	,	#	14	 30 - 34
    182625	,	#	15	 35 - 39
    174904	,	#	16	40 - 44
    166839	,	#	17	 45 - 49
    160153	,	#	18	 50 - 54
    185646	,	#	19	 55 - 59
    192761	,	#	20	 60 - 64
    172712	,	#	21	 65 - 69
    139389	,	#	22	 70 - 74
    113470	,	#	23	 75 - 79
    130396	,	#	24	80+
    117402	,	#	25	F – 0 - 4
    126649	,	#	26	5 - 9
    172800	,	#	27	10 – 15
    128000	,	#	28	16 - 19
    180464	,	#	29	20 - 24
    192417	,	#	30	25 - 29
    185546	,	#	31	 30 - 34
    193304	,	#	32	 35 - 39
    185581	,	#	33	40 - 44
    176375	,	#	34	 45 - 49
    169341	,	#	35	 50 - 54
    200638	,	#	36	 55 - 59
    207446	,	#	37	 60 - 64
    185786	,	#	38	 65 - 69
    153935	,	#	39	 70 - 74
    131480	,	#	40	 75 - 79
    185655	,	#	41	80+
    452752	,	#	42	 # 42 - 1 adult: male
    525646	,	#	43	 # 43 - 1 adult: female
    822772	,	#	44	 # 44 - 2 adults
    136760	,	#	45	 # 45 - 1 adult 1+ child
    467824	,	#	46	 # 47 - 2+ adults 1+ children
    204612	,	#	47	 # 48 - 3+ adults
    106795	,	#	48	CARERS
    862680	,	#	49	All Disability
    119565	,	#	50	 # S12000034 - 52 Aberdeenshire  
    55629	,	#	51	 # S12000041 - Angus  
    43336	,	#	52	 # S12000035 - Argyll and Bute  
    253951	,	#	53	 # S12000036 - City of Edinburgh  
    24690	,	#	54	 # S12000005 - Clackmannanshire  
    71348	,	#	55	 # S12000006 - Dumfries and Galloway  
    72641	,	#	56	 # S12000042 - Dundee City  
    56610	,	#	57	 # S12000008 - East Ayrshire  
    47623	,	#	58	 # S12000045 - East Dunbartonshire  
    53023	,	#	59	 # S12000010 - East Lothian  
    41797	,	#	60	 # S12000011 - East Renfrewshire  
    73936	,	#	61	 # S12000014 - Falkirk  
    174953	,	#	62	 # S12000047 - Fife  
    310328	,	#	63	 # S12000049 - Glasgow City  
    116222	,	#	64	 # S12000017 - Highland  
    37456	,	#	65	 # S12000018 - Inverclyde  
    44890	,	#	66	 # S12000019 - Midlothian  
    44585	,	#	67	 # S12000020 - Moray  
    12939	,	#	68	 # S12000013 - Na h-Eileanan Siar  
    65315	,	#	69	 # S12000021 - North Ayrshire  
    154798	,	#	70	 # S12000050 - North Lanarkshire  
    11007	,	#	71	 # S12000023 - Orkney Islands  
    73658	,	#	72	 # S12000048 - Perth and KinroS  
    90802	,	#	73	 # S12000038 - Renfrewshire  
    57060	,	#	74	 # S12000026 - Scottish Borders  
    10946	,	#	75	 # S12000027 - Shetland Islands  
    53678	,	#	76	 # S12000028 - South Ayrshire  
    154370	,	#	77	 # S12000029 - South Lanarkshire  
    42040	,	#	78	 # S12000030 - Stirling  
    42843	,	#	79	 # S12000039 - West Dunbartonshire  
    83724	,	#	80	 # S12000040 - West Lothian  
    747878	,	#	81	% all in employment who are - 2: professional occupations (SOC2010)
    420675	,	#	82	% all in employment who are - 3: associate prof & tech occupations (SOC2010)
    237596	,	#	83	% all in employment who are - 4: administrative and secretarial occupations (SOC2010)
    260786	,	#	84	% all in employment who are - 5: skilled trades occupations (SOC2010)
    271974	,	#	85	% all in employment who are - 6: caring, leisure and other service occupations (SOC2010)
    165890	,	#	86	% all in employment who are - 7: sales and customer service occupations (SOC2010)
    144327	,	#	87	% all in employment who are - 8: process, plant and machine operatives (SOC2010)
    254277		#	88	% all in employment who are - 9: elementary occupations (SOC2010)

]    #,88,% all in employment who are - 9: elementary occupations (SOC2010),

const DEFAULT_TARGETS_SCOTLAND_2027_HHLD_ONLY = [
    
    1394448	,	#	1	M- Total in employment- aged 16 from nomis summary + rescaled for popn projection 23-24
    86315	,	#	2	M- Total unemployed- aged 16+
    1363537	,	#	3	F- Total in employment- aged 16+
    50721	,	#	4	F- Total unemployed- aged 16+
    359753	,	#	5	private rented+rent free
    306040	,	#	6	housing association
    322526	,	#	7	las etc rented
    122207	,	#	8	M – 0 – 4 HOUSEHOLD ONLY
    132815	,	#	9	5 - 9
    181429	,	#	10	10 – 15
    116652	,	#	11	16 - 19
    162524	,	#	12	20 - 24
    178634	,	#	13	25 - 29
    172804	,	#	14	 30 - 34
    179923	,	#	15	 35 - 39
    172851	,	#	16	40 - 44
    165352	,	#	17	 45 - 49
    159036	,	#	18	 50 - 54
    184493	,	#	19	 55 - 59
    191524	,	#	20	 60 - 64
    171553	,	#	21	 65 - 69
    138083	,	#	22	 70 - 74
    111745	,	#	23	 75 - 79
    124181	,	#	24	80+
    116804	,	#	25	F – 0 - 4
    126004	,	#	26	5 - 9
    171920	,	#	27	10 – 15
    110739	,	#	28	16 - 19
    167603	,	#	29	20 - 24
    188676	,	#	30	25 - 29
    184490	,	#	31	 30 - 34
    192549	,	#	32	 35 - 39
    184965	,	#	33	40 - 44
    175799	,	#	34	 45 - 49
    168760	,	#	35	 50 - 54
    200015	,	#	36	 55 - 59
    206626	,	#	37	 60 - 64
    184860	,	#	38	 65 - 69
    152538	,	#	39	 70 - 74
    128839	,	#	40	 75 - 79
    168066	,	#	41	80+
    452752	,	#	42	 # 42 - 1 adult: male
    525646	,	#	43	 # 43 - 1 adult: female
    822772	,	#	44	 # 44 - 2 adults
    136760	,	#	45	 # 45 - 1 adult 1+ child
    467824	,	#	46	 # 47 - 2+ adults 1+ children
    204612	,	#	47	 # 48 - 3+ adults
    106795	,	#	48	CARERS
    862680	,	#	49	All Disability
    119565	,	#	50	 # S12000034 - 52 Aberdeenshire  
    55629	,	#	51	 # S12000041 - Angus  
    43336	,	#	52	 # S12000035 - Argyll and Bute  
    253951	,	#	53	 # S12000036 - City of Edinburgh  
    24690	,	#	54	 # S12000005 - Clackmannanshire  
    71348	,	#	55	 # S12000006 - Dumfries and Galloway  
    72641	,	#	56	 # S12000042 - Dundee City  
    56610	,	#	57	 # S12000008 - East Ayrshire  
    47623	,	#	58	 # S12000045 - East Dunbartonshire  
    53023	,	#	59	 # S12000010 - East Lothian  
    41797	,	#	60	 # S12000011 - East Renfrewshire  
    73936	,	#	61	 # S12000014 - Falkirk  
    174953	,	#	62	 # S12000047 - Fife  
    310328	,	#	63	 # S12000049 - Glasgow City  
    116222	,	#	64	 # S12000017 - Highland  
    37456	,	#	65	 # S12000018 - Inverclyde  
    44890	,	#	66	 # S12000019 - Midlothian  
    44585	,	#	67	 # S12000020 - Moray  
    12939	,	#	68	 # S12000013 - Na h-Eileanan Siar  
    65315	,	#	69	 # S12000021 - North Ayrshire  
    154798	,	#	70	 # S12000050 - North Lanarkshire  
    11007	,	#	71	 # S12000023 - Orkney Islands  
    73658	,	#	72	 # S12000048 - Perth and KinroS  
    90802	,	#	73	 # S12000038 - Renfrewshire  
    57060	,	#	74	 # S12000026 - Scottish Borders  
    10946	,	#	75	 # S12000027 - Shetland Islands  
    53678	,	#	76	 # S12000028 - South Ayrshire  
    154370	,	#	77	 # S12000029 - South Lanarkshire  
    42040	,	#	78	 # S12000030 - Stirling  
    42843	,	#	79	 # S12000039 - West Dunbartonshire  
    83724	,	#	80	 # S12000040 - West Lothian  
    747878	,	#	81	% all in employment who are - 2: professional occupations (SOC2010)
    420675	,	#	82	% all in employment who are - 3: associate prof & tech occupations (SOC2010)
    237596	,	#	83	% all in employment who are - 4: administrative and secretarial occupations (SOC2010)
    260786	,	#	84	% all in employment who are - 5: skilled trades occupations (SOC2010)
    271974	,	#	85	% all in employment who are - 6: caring, leisure and other service occupations (SOC2010)
    165890	,	#	86	% all in employment who are - 7: sales and customer service occupations (SOC2010)
    144327	,	#	87	% all in employment who are - 8: process, plant and machine operatives (SOC2010)
    254277	,	#	88	% all in employment who are - 9: elementary occupations (SOC2010)
 ] #,88,% all in employment who are - 9: elementary occupations (SOC2010),

    """
    Hasn't changed since 2025 version.
    """
    function make_target_row_scotland_2027!( row :: DataFrameRow, hh :: Household )
        make_target_row_scotland_2025!( row :: DataFrameRow, hh :: Household )
    end
    
    """
    Hasn't changed since 2025 version.
    """
    function initialise_target_dataframe_scotland_2027( n :: Integer )
        return initialise_target_dataframe_scotland_2025( n )
    end
    