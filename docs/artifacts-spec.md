The way the model uses artifacts is a mess and unfortunately adding the environment variables
SCOTBEN_DATA_DEVELOPING and SCOTBEN_ARTIFACT_DIR means that its functioning is beyond me, 
and I wrote almost all of it.

I'd be very interested in any proposal you had for a simpler replacement. The objectives would be:

1. The whole model including its data should install automatically using Julia's package manager, either stand-alone or as a component of e.g. a web server or Pluto notebook;
2. We can't store the live FRS-based data on GITHub because of data licencing conditions from the ESRC Data Archive (we could store test and synthetic data there, should we have some);
3. Ideally there will be two versions of all the data: a synthetic generated one which all users will download automatically with the ScotBen package and a 'true' dataset which is downloadable only by people I know have rights from the ESRC Data Archive (such as academics and Government officials). Currently I don't have a plausible synthetic dataset since all the generators I've tried are rubbish. I have a plan to generate a synthetic dataset semi-manually though;
4. Windows Defender and likely other security services blocked artifact downloads, hence the "windows" exceptions all over the system. There would ideally be some workaround for these security systems;
5. The settings for this are mostly in [preferences.ScottishTaxBenefitModel] of Project.toml. This section also provides data to populate the Settings struct in RunSettings. I'd be open to putting them somewhere else if it simplifies things; and
6. Having switches for SCOTBEN_DATA_DEVELOPING is a very good idea but I'm a little uncomfortable having them as environment variables.