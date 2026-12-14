use strict;
use Test::More tests => 21;

BEGIN { use_ok( "EPrints" ); }
BEGIN { use_ok( "EPrints::Test" ); }

my $session = EPrints::Test::get_test_session( 0 );
ok(defined $session, 'opened an EPrints::Session object');

my $database = $session->get_database();
ok( defined $database, "database defined" );

my $dataset = $session->dataset( "cachemap" );

my $cachemap;

$cachemap = $dataset->create_dataobj( {
	oneshot => 'TRUE',
} );
$cachemap->create_sql_table( $dataset );
ok( $database->has_table( $cachemap->get_sql_table_name ), "create_sql_table" );

&cleanup();

my $fake_time = time() - 2 * 3600;

for(1..10)
{
	$cachemap = $dataset->create_dataobj( {
		oneshot => 'TRUE',
		created => $fake_time,
	} );
	$cachemap->create_sql_table( $dataset );
}

$cachemap = $dataset->create_dataobj( {
	oneshot => 'TRUE',
} );
$cachemap->create_sql_table( $dataset );

do {
	local $session->{config}->{cache_maxlife} = 1;
	BAIL_OUT "Expected to set config but didn't" if $session->config( "cache_maxlife" ) != 1;

	my $dropped = EPrints::DataObj::Cachemap->cleanup( $session );

	is( $dropped, 10, "expired all old cachemaps" );
	is( $session->get_database->count_table( $dataset->get_sql_table_name ), 1, "didn't expire current cachemap" );
};

&cleanup();

do {
	local $session->{config}->{cache_max} = 5;
	for(1..10)
	{
		my $cachemap = $dataset->create_dataobj( {
			oneshot => 'TRUE',
			created => $fake_time,
		} );
		$cachemap->create_sql_table( $dataset );
	}
	is( $session->get_database->count_table( $dataset->get_sql_table_name ), 5, "cache_max limits tables created" );
};

&cleanup();

# LIST cache regression tests.
foreach my $dataset_name ( "eprint", "subject" )
{
	my $src_dataset = $session->dataset( $dataset_name );

	foreach my $size ( 0, 1, 499, 500, 501, 2834 )
	{
		my @ids;

		if( $dataset_name eq "eprint" )
		{
			@ids = map { $_ % 97 + 1 } (1..$size);
		}
		else
		{
			my @examples = (
				"ROOT",
				"Physics",
				"A-123",
				"O'Reilly",
				'double"quote',
				'back\slash',
				"with space",
			);

			@ids = map {
				$examples[($_ - 1) % scalar(@examples)]
			} (1..$size);
		}

		my $cachemap = $dataset->create_dataobj( {
			oneshot => 'TRUE',
		} );

		$cachemap->create_sql_table( $src_dataset );

		$database->_cache_from_LIST(
			$cachemap,
			$src_dataset,
			"LIST",
			undef,
			\@ids
		);

		my $table = $database->quote_identifier(
			$cachemap->get_sql_table_name
		);

		my $sth = $database->prepare(
			"SELECT * FROM ".$table." ORDER BY pos"
		);

		$sth->execute;

		my $rows = $sth->fetchall_arrayref;

		my @expected = map {
			[$_ + 1, $ids[$_]]
		} (0..$#ids);

		is_deeply(
			$rows,
			\@expected,
			"LIST cache: $dataset_name, $size records"
		);

		$sth->finish;
		$cachemap->remove;
	}
}

$session->terminate;

ok(1);

sub cleanup
{
# clear all current cachemaps
	$dataset->search->map(sub {
		my( undef, undef, $cachemap ) = @_;

		$cachemap->remove;
	} );
}

=head1 COPYRIGHT AND LICENSE

=begin COPYRIGHT_AND_LICENSE

Copyright University of Southampton under the GNU Lesser General Public License. See README at https://github.com/eprints/eprints3.5 for further information.

EPrints 3.5 is supplied by EPrints Services.

=end COPYRIGHT_AND_LICENSE
